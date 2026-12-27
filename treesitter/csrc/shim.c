// The one piece of C in ycode: loads tree-sitter grammars from shared libraries and runs a
// highlight query over a buffer. Everything above this file is Blood.
#include <dlfcn.h>
#if defined(__APPLE__)
#include <malloc/malloc.h>
#elif defined(__GLIBC__)
#include <malloc.h>
#endif
#include <pthread.h>
#include <regex.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <tree_sitter/api.h>
#include <unistd.h>

// ---- Memory for one file at a time

// While a worker reads a file, what tree-sitter asks for comes from here: a pointer moves along
// chunks that are the thread's own, and the whole file's worth goes at once. No lock, no search for
// a place, no walk over the tree to free it, and no holes left between what the editor keeps.
typedef struct Chunk { struct Chunk *next; size_t size; } Chunk;
typedef struct Spare { struct Spare *next; } Spare;

#define FIRST_CHUNK ((size_t)1 << 20)
#define MOST_KEPT ((size_t)16 << 20)
#define CLASSES 33

typedef struct {
    bool on;
    Chunk *first, *chunk;  // all of them, and the one being filled
    char *at, *end;
    Spare *spare[CLASSES]; // freed blocks of up to 512 bytes, by size in sixteens
} Arena;

static _Thread_local Arena t_arena;

// Each block has its size in front of it. Sizes end on 8 past a multiple of 16, as with malloc.
#define SIZE_OF(p) (((size_t *)(p))[-1])

static void arena_enter(Arena *a, Chunk *c) {
    a->chunk = c;
    a->at = (char *)(c + 1);
    a->end = (char *)c + c->size;
}

static void arena_chunk(Arena *a, size_t need) {
    // One that an earlier file left may do.
    Chunk *last = a->chunk;
    if (last && last->next && last->next->size >= need + sizeof(Chunk)) { arena_enter(a, last->next); return; }
    size_t size = last ? last->size * 2 : FIRST_CHUNK;
    while (size < need + sizeof(Chunk)) size *= 2;
    Chunk *c = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (c == MAP_FAILED) { fprintf(stderr, "ycode: no memory for %zu bytes\n", need); abort(); }
    c->size = size;
    c->next = last ? last->next : NULL;
    if (last) last->next = c; else a->first = c;
    arena_enter(a, c);
}

static void *arena_take(Arena *a, size_t n) {
    size_t size = ((n + 7) & ~(size_t)15) + 8;
    size_t class = (size + 8) / 16;
    if (class < CLASSES && a->spare[class]) {
        Spare *s = a->spare[class];
        a->spare[class] = s->next;
        return s;
    }
    if (!a->chunk || (size_t)(a->end - a->at) < size + 8) arena_chunk(a, size + 8);
    size_t *p = (size_t *)a->at;
    a->at += size + 8;
    *p = size;
    return p + 1;
}

static void arena_give(Arena *a, void *p) {
    size_t class = (SIZE_OF(p) + 8) / 16;
    if (class >= CLASSES) return;
    ((Spare *)p)->next = a->spare[class];
    a->spare[class] = p;
}

// Empties it for the next file, or for good with `keep` 0.
static void arena_clear(Arena *a, size_t keep) {
    size_t held = 0;
    for (Chunk **link = &a->first; *link;) {
        Chunk *c = *link;
        held += c->size;
        if (held > keep) { *link = c->next; munmap(c, c->size); } else link = &c->next;
    }
    memset(a->spare, 0, sizeof(a->spare));
    a->chunk = NULL;
    a->at = a->end = NULL;
    if (a->first) arena_enter(a, a->first);
}

static void *checked(void *p, size_t n) {
    if (!p && n) { fprintf(stderr, "ycode: no memory for %zu bytes\n", n); abort(); }
    return p;
}

static void *ts_take(size_t n) { return t_arena.on ? arena_take(&t_arena, n) : checked(malloc(n), n); }

static void *ts_take_clear(size_t count, size_t n) {
    if (!t_arena.on) return checked(calloc(count, n), count * n);
    return memset(arena_take(&t_arena, count * n), 0, count * n);
}

static void *ts_take_more(void *p, size_t n) {
    Arena *a = &t_arena;
    if (!a->on) return checked(realloc(p, n), n);
    if (!p) return arena_take(a, n);
    size_t had = SIZE_OF(p);
    if (n <= had) return p;
    // The last block grows where it is.
    size_t size = ((n + 7) & ~(size_t)15) + 8;
    if ((char *)p + had == a->at && (size_t)(a->end - (char *)p) >= size) {
        SIZE_OF(p) = size;
        a->at = (char *)p + size;
        return p;
    }
    void *to = arena_take(a, n);
    memcpy(to, p, had);
    arena_give(a, p);
    return to;
}

static void ts_give(void *p) {
    if (!p) return;
    if (t_arena.on) arena_give(&t_arena, p); else free(p);
}

typedef struct {
    const TSLanguage *lang;
    TSParser *parser;
    TSQuery *query;
    TSQuery *decl_query; // copy of `query` with all non-`decl.*` patterns disabled, for background indexing
    uint8_t *decl_kind;  // per-capture: 0 = not decl, 1 = decl.*, 2 = decl.func*
    bool has_decl;
    TSQueryCursor *cursor; // main-thread reusable cursor for `yc_ts_captures`
    regex_t *regex;      // one slot per query string, compiled if a #match? names it
    uint8_t *regex_set;  // 1 = compiled
    char *source;        // the query's text, until it is compiled
    uint32_t source_len;
    int64_t state;       // COMING, READY, or the byte offset of the query's error; under g_made_lock
} Grammar;

#define COMING -2
#define READY -1
#define MAX_GRAMMARS 128
static Grammar g_table[MAX_GRAMMARS];
static uint32_t g_len = 0;

static Grammar *grammar_at(uint32_t h) { return h == 0 || h > g_len ? NULL : &g_table[h - 1]; }

// Loads `symbol` (such as tree_sitter_go) from `path`. Returns a handle, or 0.
uint32_t yc_ts_load(const char *path, const char *symbol) {
    if (g_len >= MAX_GRAMMARS) return 0;
    if (g_len == 0) ts_set_allocator(ts_take, ts_take_clear, ts_take_more, ts_give);
    void *lib = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!lib) return 0;
    const TSLanguage *(*entry)(void);
    void *sym = dlsym(lib, symbol);
    if (!sym) { dlclose(lib); return 0; }
    memcpy(&entry, &sym, sizeof(entry));
    const TSLanguage *lang = entry();
    TSParser *p = ts_parser_new();
    if (!lang || !p || !ts_parser_set_language(p, lang)) {
        if (p) ts_parser_delete(p);
        dlclose(lib);
        return 0;
    }
    g_table[g_len] = (Grammar){.lang = lang, .parser = p, .cursor = ts_query_cursor_new()};
    return ++g_len;
}

static pthread_mutex_t g_made_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_made = PTHREAD_COND_INITIALIZER;

// Compiles a highlight query. Returns READY, or the byte offset of the error.
static int64_t compile(Grammar *g, const char *src, uint32_t len) {
    uint32_t at = 0;
    TSQueryError err = TSQueryErrorNone;
    TSQuery *q = ts_query_new(g->lang, src, len, &at, &err);
    if (!q) return (int64_t)at;
    uint32_t n = ts_query_string_count(q);
    g->query = q;
    g->regex = calloc(n ? n : 1, sizeof(regex_t));
    g->regex_set = calloc(n ? n : 1, 1);
    if (!g->regex || !g->regex_set) return 0;
    // Compiled here, so that the workers only read them.
    uint32_t pcount = ts_query_pattern_count(q);
    for (uint32_t p = 0; p < pcount; p++) {
        uint32_t steps = 0;
        const TSQueryPredicateStep *s = ts_query_predicates_for_pattern(q, p, &steps);
        for (uint32_t i = 0; i + 2 < steps; i++) {
            if (s[i].type != TSQueryPredicateStepTypeString || s[i + 2].type != TSQueryPredicateStepTypeString) continue;
            uint32_t len = 0, id = s[i + 2].value_id;
            const char *op = ts_query_string_value_for_id(q, s[i].value_id, &len);
            if ((strcmp(op, "match?") != 0 && strcmp(op, "not-match?") != 0) || g->regex_set[id]) continue;
            g->regex_set[id] = regcomp(&g->regex[id], ts_query_string_value_for_id(q, id, &len), REG_EXTENDED | REG_NOSUB) == 0;
        }
    }
    // Precompute capture classification and a stripped decl-only query for background symbol indexing.
    uint32_t ccount = ts_query_capture_count(q);
    g->decl_kind = calloc(ccount ? ccount : 1, 1);
    bool any_decl_cap = false;
    if (g->decl_kind) {
        for (uint32_t c = 0; c < ccount; c++) {
            uint32_t clen = 0;
            const char *cname = ts_query_capture_name_for_id(q, c, &clen);
            if (clen >= 5 && memcmp(cname, "decl.", 5) == 0) {
                g->decl_kind[c] = (clen >= 9 && memcmp(cname, "decl.func", 9) == 0) ? 2 : 1;
                any_decl_cap = true;
            }
        }
    }
    if (any_decl_cap) {
        TSQuery *dq = ts_query_copy(q);
        if (dq) {
            bool active = false;
            for (uint32_t p = 0; p < pcount; p++) {
                bool has = false;
                for (uint32_t c = 0; c < ccount; c++) {
                    if (g->decl_kind[c] && ts_query_capture_quantifier_for_id(dq, p, c) != TSQuantifierZero) {
                        has = true;
                        break;
                    }
                }
                if (has) active = true; else ts_query_disable_pattern(dq, p);
            }
            g->decl_query = dq;
            g->has_decl = active;
        }
    }
    return READY;
}

static void *compiler(void *of) {
    Grammar *g = of;
    int64_t said = compile(g, g->source, g->source_len);
    free(g->source);
    g->source = NULL;
    pthread_mutex_lock(&g_made_lock);
    g->state = said;
    pthread_cond_broadcast(&g_made);
    pthread_mutex_unlock(&g_made_lock);
    return NULL;
}

// Starts to compile a highlight query on a thread of its own: Swift's takes a third of a second.
void yc_ts_set_query(uint32_t h, const uint8_t *src, size_t len) {
    Grammar *g = grammar_at(h);
    if (!g) return;
    g->state = COMING;
    g->source_len = (uint32_t)len;
    g->source = malloc(len ? len : 1);
    if (!g->source) { g->state = 0; return; }
    memcpy(g->source, src, len);
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    pthread_attr_setstacksize(&attr, 4u << 20);
    pthread_t t;
    if (pthread_create(&t, &attr, compiler, g) != 0) compiler(g);
    pthread_attr_destroy(&attr);
}

// Waits up to `ms` for the query. Returns COMING, READY, or the byte offset of its error.
int64_t yc_ts_ready(uint32_t h, uint32_t ms) {
    Grammar *g = grammar_at(h);
    if (!g) return 0;
    struct timespec until;
    clock_gettime(CLOCK_REALTIME, &until);
    until.tv_sec += ms / 1000;
    until.tv_nsec += (long)(ms % 1000) * 1000000;
    if (until.tv_nsec >= 1000000000) { until.tv_sec++; until.tv_nsec -= 1000000000; }
    pthread_mutex_lock(&g_made_lock);
    while (g->state == COMING && ms > 0) {
        if (pthread_cond_timedwait(&g_made, &g_made_lock, &until) != 0) break;
    }
    int64_t state = g->state;
    pthread_mutex_unlock(&g_made_lock);
    return state;
}

uint32_t yc_ts_capture_count(uint32_t h) {
    Grammar *g = grammar_at(h);
    return g && g->query ? ts_query_capture_count(g->query) : 0;
}

// Copies capture `ix`'s name into `out` and returns its length.
size_t yc_ts_capture_name(uint32_t h, uint32_t ix, uint8_t *out, size_t cap) {
    Grammar *g = grammar_at(h);
    if (!g || !g->query || ix >= ts_query_capture_count(g->query)) return 0;
    uint32_t n = 0;
    const char *s = ts_query_capture_name_for_id(g->query, ix, &n);
    size_t k = n < cap ? n : cap;
    memcpy(out, s, k);
    return k;
}

static bool node_text(const TSQueryMatch *m, uint32_t cap_id, const uint8_t *src, const uint8_t **t, uint32_t *n) {
    for (uint16_t i = 0; i < m->capture_count; i++) {
        if (m->captures[i].index != cap_id) continue;
        uint32_t a = ts_node_start_byte(m->captures[i].node), b = ts_node_end_byte(m->captures[i].node);
        *t = src + a;
        *n = b - a;
        return true;
    }
    return false;
}

static bool match_regex(Grammar *g, uint32_t str_id, const uint8_t *t, uint32_t n) {
    if (!g->regex_set[str_id]) return false;
    char buf[256];
    if (n >= sizeof(buf)) return false;
    memcpy(buf, t, n);
    buf[n] = 0;
    return regexec(&g->regex[str_id], buf, 0, NULL, 0) == 0;
}

// Evaluates #eq?, #match? (POSIX extended), #any-of? and their not- forms.
static bool predicates_hold(Grammar *g, const TSQueryMatch *m, const uint8_t *src) {
    uint32_t steps = 0;
    const TSQueryPredicateStep *s = ts_query_predicates_for_pattern(g->query, m->pattern_index, &steps);
    for (uint32_t i = 0; i < steps;) {
        uint32_t end = i;
        while (end < steps && s[end].type != TSQueryPredicateStepTypeDone) end++;
        if (end - i >= 3 && s[i].type == TSQueryPredicateStepTypeString && s[i + 1].type == TSQueryPredicateStepTypeCapture) {
            uint32_t len = 0;
            const char *op = ts_query_string_value_for_id(g->query, s[i].value_id, &len);
            bool negate = strncmp(op, "not-", 4) == 0;
            if (negate) op += 4;
            const uint8_t *t = NULL;
            uint32_t n = 0;
            if (node_text(m, s[i + 1].value_id, src, &t, &n)) {
                bool known = true, ok = false;
                if (strcmp(op, "match?") == 0) {
                    ok = match_regex(g, s[i + 2].value_id, t, n);
                } else if (strcmp(op, "eq?") == 0 || strcmp(op, "any-of?") == 0) {
                    for (uint32_t k = i + 2; k < end && !ok; k++) {
                        if (s[k].type == TSQueryPredicateStepTypeString) {
                            uint32_t vl = 0;
                            const char *v = ts_query_string_value_for_id(g->query, s[k].value_id, &vl);
                            ok = vl == n && memcmp(v, t, n) == 0;
                        } else {
                            const uint8_t *t2 = NULL;
                            uint32_t n2 = 0;
                            ok = node_text(m, s[k].value_id, src, &t2, &n2) && n2 == n && memcmp(t, t2, n) == 0;
                        }
                    }
                } else {
                    known = false;
                }
                if (known && ok == negate) return false;
            }
        }
        i = end + 1;
    }
    return true;
}

// The captures in bytes `from..to` of a tree, as yc_ts_captures writes them.
typedef struct {
    uint32_t *out;
    size_t n;
    uint32_t from, to;
} Found;

// A text that stays parsed between edits, so an edit costs what it touches.
typedef struct {
    TSTree *tree;
    uint8_t *src;
    size_t len, cap;
    uint32_t grammar;
    bool used;
    // Bytes of `src` whose captures the caller hasn't been told of.
    uint32_t from, to;
    // A parse that is taking too long to wait for.
    struct Late *late;
    // How many milliseconds the last parse took.
    uint64_t took;
    // What a thread found in `tree`, until it is asked for.
    Found found;
} Held;

// Its thread owns all of this until `done`.
typedef struct Late {
    pthread_t thread;
    Grammar *grammar;
    TSParser *parser;
    TSTree *old, *tree;
    uint8_t *src;
    size_t len;
    uint32_t from, to;
    uint64_t began, took;
    Found found;
    atomic_bool stop, done;
    bool joined;
} Late;

static Held *g_held = NULL;
static uint32_t g_held_len = 0;

static Held *held_at(uint32_t t) { return t == 0 || t > g_held_len || !g_held[t - 1].used ? NULL : &g_held[t - 1]; }

static void end_late(Held *t) {
    Late *l = t->late;
    if (!l) return;
    atomic_store(&l->stop, true);
    if (!l->joined) pthread_join(l->thread, NULL);
    if (l->old) ts_tree_delete(l->old);
    if (l->tree) ts_tree_delete(l->tree);
    free(l->src);
    free(l->found.out);
    free(l);
    t->late = NULL;
}

static void forget(Held *t) {
    end_late(t);
    if (t->tree) ts_tree_delete(t->tree);
    free(t->src);
    free(t->found.out);
    t->found = (Found){0};
    t->tree = NULL;
    t->src = NULL;
    t->len = 0;
    t->cap = 0;
}

static bool ensure_src(Held *t, size_t need) {
    size_t want = need ? need : 1;
    if (t->src && t->cap >= want) return true;
    size_t cap = t->cap ? t->cap * 2 : 4096;
    while (cap < want) cap *= 2;
    uint8_t *next = realloc(t->src, cap);
    if (!next) return false;
    t->src = next;
    t->cap = cap;
    return true;
}

// Makes room for one text. Returns its handle, or 0.
uint32_t yc_ts_hold(void) {
    uint32_t i = 0;
    while (i < g_held_len && g_held[i].used) i++;
    if (i == g_held_len) {
        Held *more = realloc(g_held, (g_held_len + 1) * sizeof(Held));
        if (!more) return 0;
        g_held = more;
        g_held_len++;
    }
    g_held[i] = (Held){.used = true};
    return i + 1;
}

void yc_ts_drop(uint32_t text) {
    Held *t = held_at(text);
    if (!t) return;
    forget(t);
    t->used = false;
}

static TSPoint point_at_from(const uint8_t *src, size_t from, TSPoint p, size_t to) {
    const uint8_t *cur = src + from, *end = src + to, *nl;
    while (cur < end && (nl = memchr(cur, '\n', (size_t)(end - cur)))) {
        p.row++;
        p.column = 0;
        cur = nl + 1;
    }
    p.column += (uint32_t)(end - cur);
    return p;
}

static TSPoint point_at(const uint8_t *src, size_t at) {
    return point_at_from(src, 0, (TSPoint){0, 0}, at);
}

// Rows to recolour around an edit. A query can colour one node by what its neighbour says, so
// the nodes around the edit are redone too, up to this many rows.
#define AROUND 120

typedef struct { const uint8_t *src; size_t len; } Text;

static const char *read_text(void *payload, uint32_t at, TSPoint point, uint32_t *n) {
    (void)point;
    const Text *t = payload;
    *n = at < t->len ? (uint32_t)(t->len - at) : 0;
    return *n ? (const char *)t->src + at : "";
}

static uint64_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint64_t)t.tv_sec * 1000 + (uint64_t)t.tv_nsec / 1000000;
}

static bool past(TSParseState *s) { return now_ms() >= *(const uint64_t *)s->payload; }

static bool told_to_stop(TSParseState *s) { return atomic_load(&((Late *)s->payload)->stop); }

// When `stop` says so this returns NULL. The parser could go on from there, but what it makes of broken
// code then isn't always what it makes of it in one go, so it is to be reset.
static TSTree *parse(TSParser *p, const TSTree *old, const uint8_t *src, size_t len, bool (*stop)(TSParseState *), void *payload) {
    Text text = {src, len};
    TSInput in = {.payload = &text, .read = read_text, .encoding = TSInputEncodingUTF8};
    return ts_parser_parse_with_options(p, old, in, (TSParseOptions){.payload = payload, .progress_callback = stop});
}

// Where `a` and `b` differ: they share `*head` bytes at the start and `*tail` at the end.
static void differ(const uint8_t *a, size_t alen, const uint8_t *b, size_t blen, size_t *head, size_t *tail) {
    size_t n = alen < blen ? alen : blen, h = 0, z = 0;
    while (h + 4096 <= n && memcmp(a + h, b + h, 4096) == 0) h += 4096;
    while (h < n && a[h] == b[h]) h++;
    while (z + 4096 <= n - h && memcmp(a + alen - z - 4096, b + blen - z - 4096, 4096) == 0) z += 4096;
    while (z < n - h && a[alen - 1 - z] == b[blen - 1 - z]) z++;
    *head = h;
    *tail = z;
}

// Widens `from..to` to what parsing changed, and to the nodes around that.
static void widen(const TSTree *old, const TSTree *tree, size_t len, uint32_t *from, uint32_t *to) {
    uint32_t n = 0;
    TSRange *r = ts_tree_get_changed_ranges(old, tree, &n);
    for (uint32_t i = 0; i < n; i++) {
        if (r[i].start_byte < *from) *from = r[i].start_byte;
        if (r[i].end_byte > *to) *to = r[i].end_byte;
    }
    free(r);
    TSNode node = ts_node_descendant_for_byte_range(ts_tree_root_node(tree), *from, *to);
    while (!ts_node_is_null(node) && ts_node_end_point(node).row - ts_node_start_point(node).row <= AROUND) {
        if (ts_node_start_byte(node) < *from) *from = ts_node_start_byte(node);
        if (ts_node_end_byte(node) > *to) *to = ts_node_end_byte(node);
        node = ts_node_parent(node);
    }
    if (*to > len) *to = (uint32_t)len;
}

static size_t captures_in(Grammar *g, const TSTree *tree, const uint8_t *src, uint32_t from, uint32_t to, uint32_t *out, size_t cap, atomic_bool *stop) {
    bool own = stop != NULL || !g->cursor;
    TSQueryCursor *c = own ? ts_query_cursor_new() : g->cursor;
    ts_query_cursor_set_byte_range(c, from, to);
    ts_query_cursor_exec(c, g->query, ts_tree_root_node(tree));
    TSQueryMatch m;
    uint32_t ci = 0;
    size_t n = 0;
    while (!(stop && atomic_load(stop)) && ts_query_cursor_next_capture(c, &m, &ci)) {
        TSNode node = m.captures[ci].node;
        uint32_t a = ts_node_start_byte(node), b = ts_node_end_byte(node);
        if (b <= from || a >= to || !predicates_hold(g, &m, src)) continue;
        if ((n + 1) * 3 <= cap) {
            out[n * 3] = a;
            out[n * 3 + 1] = b;
            out[n * 3 + 2] = m.captures[ci].index;
        }
        n++;
    }
    if (own) ts_query_cursor_delete(c);
    return n;
}

// Finds the captures of the rows that `l` changed, which is what the caller asks for next.
static void capture_late(Late *l) {
    if (!l->len || yc_ts_ready((uint32_t)(l->grammar - g_table) + 1, 0) != READY) return;
    uint32_t from = l->from < l->len ? l->from : (uint32_t)l->len - 1, to = l->to;
    while (from > 0 && l->src[from - 1] != '\n') from--;
    while (to < l->len && l->src[to] != '\n') to++;
    if (to < l->len) to++;
    size_t cap = (size_t)(to - from) + 1024;
    uint32_t *out = malloc(cap * sizeof(*out));
    if (!out) return;
    size_t n = captures_in(l->grammar, l->tree, l->src, from, to, out, cap, &l->stop);
    if (n * 3 > cap || atomic_load(&l->stop)) { free(out); return; }
    uint32_t *fit = realloc(out, (n ? n * 3 : 1) * sizeof(*out));
    l->found = (Found){.out = fit ? fit : out, .n = n, .from = from, .to = to};
}

static void *parse_late(void *arg) {
    Late *l = arg;
    l->tree = parse(l->parser, l->old, l->src, l->len, told_to_stop, l);
    ts_parser_delete(l->parser);
    if (l->tree) widen(l->old, l->tree, l->len, &l->from, &l->to);
    l->took = now_ms() - l->began;
    if (l->tree) capture_late(l);
    atomic_store(&l->done, true);
    return NULL;
}

// Takes the finished tree in, though the caller may have moved on to a newer text.
static void take_late(Held *t) {
    Late *l = t->late;
    if (!l) return;
    // A tree that is there is of use, even if its captures aren't.
    atomic_store(&l->stop, true);
    pthread_join(l->thread, NULL);
    l->joined = true;
    if (l->tree) {
        ts_tree_delete(t->tree);
        free(t->src);
        free(t->found.out);
        t->found = l->found;
        l->found = (Found){0};
        t->tree = l->tree;
        t->src = l->src;
        t->len = l->len;
        t->cap = l->len;
        t->from = l->from;
        t->to = l->to;
        t->took = l->took;
        l->tree = NULL;
        l->src = NULL;
    }
    end_late(t);
}

// 0 when nothing is parsed on the side for `text`, 1 while something is, 2 once it is there.
uint32_t yc_ts_late(uint32_t text) {
    Held *t = held_at(text);
    return !t || !t->late ? 0 : atomic_load(&t->late->done) ? 2 : 1;
}

static uint32_t start_late(Grammar *g, Held *t, TSTree *old, uint8_t *copy, size_t len, uint32_t from, uint32_t to, uint32_t old_begin, uint32_t old_end, uint64_t began) {
    ts_parser_reset(g->parser);
    TSParser *next = ts_parser_new();
    Late *l = next && ts_parser_set_language(next, g->lang) ? calloc(1, sizeof(Late)) : NULL;
    if (l) {
        *l = (Late){.grammar = g, .parser = next, .old = old, .src = copy, .len = len, .from = from, .to = to, .began = began};
        pthread_attr_t attr;
        pthread_attr_init(&attr);
        pthread_attr_setstacksize(&attr, 4u << 20);
        bool went = pthread_create(&l->thread, &attr, parse_late, l) == 0;
        pthread_attr_destroy(&attr);
        if (went) {
            // The caller guesses at these bytes for now, so they are to be told of later even
            // if the text goes back to what it was.
            uint32_t end = old_end, begin = old_begin;
            if (end == begin && end < t->len) end++;
            if (t->to <= t->from) { t->from = begin; t->to = end; }
            if (begin < t->from) t->from = begin;
            if (end > t->to) t->to = end;
            t->late = l;
            return 3;
        }
        free(l);
    }
    if (next) ts_parser_delete(next);
    ts_tree_delete(old);
    free(copy);
    return 0;
}

// Parses `src`, which replaces what `text` held. `out` gets the bytes whose captures may differ.
// Returns 1 when that is part of the text, 2 when it is all of it, and 0 on failure. When an edit
// takes more than `ms` to parse (UINT32_MAX is no limit), a thread does it: this returns 3,
// and `out` gets the bytes that differ from the text of the call before. Call again with the
// same text once yc_ts_late says 2.
uint32_t yc_ts_update(uint32_t h, uint32_t text, const uint8_t *src, size_t len, uint32_t ms, uint32_t *out, size_t cap) {
    Grammar *g = grammar_at(h);
    Held *t = held_at(text);
    if (!g || !t || cap < 2 || len > UINT32_MAX) return 0;
    if (t->grammar != h) forget(t);
    if (!t->tree) {
        if (!ensure_src(t, len)) return 0;
        if (len) memcpy(t->src, src, len);
        TSTree *tree = parse(g->parser, NULL, t->src, len, NULL, NULL);
        if (!tree) { ts_parser_reset(g->parser); return 0; }
        t->tree = tree;
        t->len = len;
        t->grammar = h;
        t->used = true;
        t->from = t->to = 0;
        t->took = 0;
        out[0] = 0;
        out[1] = (uint32_t)len;
        return 2;
    }
    // What the caller last saw, before a parse on the side is dropped or taken in.
    size_t a, z;
    const Late *seen = t->late;
    differ(src, len, seen ? seen->src : t->src, seen ? seen->len : t->len, &a, &z);
    out[0] = (uint32_t)a;
    out[1] = (uint32_t)(len - z);
    take_late(t);

    differ(src, len, t->src, t->len, &a, &z);
    if (a == len && len == t->len) {
        // This very text is parsed, on the side as a rule. All there is to tell is what that changed.
        if (t->to > t->from) { out[0] = t->from; out[1] = t->to; }
        t->from = t->to = 0;
        return 1;
    }
    TSTree *old = ts_tree_copy(t->tree);
    uint32_t from = (uint32_t)a, to = (uint32_t)(len - z);
    if (a + z < len || len != t->len) {
        TSPoint start_pt = point_at(src, a);
        TSInputEdit e = {
            .start_byte = (uint32_t)a, .old_end_byte = (uint32_t)(t->len - z), .new_end_byte = (uint32_t)(len - z),
            .start_point = start_pt,
            .old_end_point = point_at_from(t->src, a, start_pt, t->len - z),
            .new_end_point = point_at_from(src, a, start_pt, len - z),
        };
        ts_tree_edit(old, &e);
    }
    if (t->to > t->from) {
        // What a parse on the side changed is told of now, moved to where this text has it.
        uint32_t end = t->to > t->len - z ? (uint32_t)(t->to + len - t->len) : t->to;
        if (t->from < from) from = t->from;
        if (end > to) to = end;
    }
    // Half-typed code can take long at every key. After one that did, the next goes to a thread at once.
    if (ms != UINT32_MAX && t->took > ms) ms = 0;
    uint64_t began = now_ms(), due = began + ms;
    TSTree *tree = parse(g->parser, old, src, len, ms == UINT32_MAX ? NULL : past, &due);
    if (!tree) {
        uint8_t *copy = malloc(len ? len : 1);
        if (!copy) { ts_parser_reset(g->parser); ts_tree_delete(old); return 0; }
        if (len) memcpy(copy, src, len);
        return start_late(g, t, old, copy, len, from, to, (uint32_t)a, (uint32_t)(t->len - z), began);
    }
    widen(old, tree, len, &from, &to);
    ts_tree_delete(old);
    if (!ensure_src(t, len)) { ts_tree_delete(tree); return 0; }
    if (len != t->len && z > 0) memmove(t->src + len - z, t->src + t->len - z, z);
    if (len - z > a) memcpy(t->src + a, src + a, len - z - a);
    ts_tree_delete(t->tree);
    free(t->found.out);
    t->found = (Found){0};
    t->tree = tree;
    t->len = len;
    t->grammar = h;
    t->used = true;
    t->from = t->to = 0;
    t->took = now_ms() - began;
    out[0] = from;
    out[1] = to;
    return 1;
}

// Incremental fast path: replaces bytes `old_start..old_end` (starting at `start_row`, col 0) in
// the held text with `repl[0..repl_len]`, avoiding full-file flattening, diffing, and point scans.
// Returns 1 on success, 3 when moved to a background thread, or 0 if the caller should fall back
// to `yc_ts_update`.
uint32_t yc_ts_splice(uint32_t h, uint32_t text, uint32_t old_start, uint32_t old_end, uint32_t start_row, const uint8_t *repl, size_t repl_len, uint32_t ms, uint32_t *out, size_t cap) {
    Grammar *g = grammar_at(h);
    Held *t = held_at(text);
    if (!g || !t || cap < 2 || !t->tree || t->grammar != h || t->late) return 0;
    if (old_start > old_end || old_end > t->len) return 0;
    size_t old_span = (size_t)(old_end - old_start);
    size_t new_len = t->len - old_span + repl_len;
    if (new_len > UINT32_MAX) return 0;

    size_t a = 0, z = 0;
    differ(repl, repl_len, t->src + old_start, old_span, &a, &z);
    size_t edit_start = (size_t)old_start + a;
    size_t edit_old_end = (size_t)old_end - z;
    size_t edit_new_end = (size_t)old_start + repl_len - z;
    if (edit_start == edit_old_end && edit_start == edit_new_end) {
        out[0] = t->from;
        out[1] = t->to;
        t->from = t->to = 0;
        return 1;
    }

    TSPoint base_pt = {.row = start_row, .column = 0};
    TSPoint start_pt = point_at_from(repl, 0, base_pt, a);
    TSPoint old_end_pt = point_at_from(t->src + old_start, a, start_pt, old_span - z);
    TSPoint new_end_pt = point_at_from(repl, a, start_pt, repl_len - z);

    TSTree *old = ts_tree_copy(t->tree);
    TSInputEdit e = {
        .start_byte = (uint32_t)edit_start,
        .old_end_byte = (uint32_t)edit_old_end,
        .new_end_byte = (uint32_t)edit_new_end,
        .start_point = start_pt,
        .old_end_point = old_end_pt,
        .new_end_point = new_end_pt,
    };
    ts_tree_edit(old, &e);

    uint32_t from = (uint32_t)edit_start, to = (uint32_t)edit_new_end;
    if (t->to > t->from) {
        uint32_t end = t->to > edit_old_end ? (uint32_t)(t->to + new_len - t->len) : t->to;
        if (t->from < from) from = t->from;
        if (end > to) to = end;
    }

    size_t old_mid_len = edit_old_end - edit_start;
    size_t new_mid_len = edit_new_end - edit_start;
    size_t tail_len = t->len - edit_old_end;
    uint8_t stack_saved[512];
    uint8_t *saved = old_mid_len <= sizeof(stack_saved) ? stack_saved : malloc(old_mid_len);
    if (!saved) { ts_tree_delete(old); return 0; }
    if (old_mid_len) memcpy(saved, t->src + edit_start, old_mid_len);
    if (!ensure_src(t, new_len)) {
        if (saved != stack_saved) free(saved);
        ts_tree_delete(old);
        return 0;
    }
    if (new_len != t->len && tail_len) memmove(t->src + edit_new_end, t->src + edit_old_end, tail_len);
    if (new_mid_len) memcpy(t->src + edit_start, repl + a, new_mid_len);

    if (ms != UINT32_MAX && t->took > ms) ms = 0;
    uint64_t began = now_ms(), due = began + ms;
    TSTree *tree = parse(g->parser, old, t->src, new_len, ms == UINT32_MAX ? NULL : past, &due);
    if (!tree) {
        uint8_t *copy = malloc(new_len ? new_len : 1);
        if (copy && new_len) memcpy(copy, t->src, new_len);
        // Roll back in-place edit so `t->src` stays consistent with `t->tree`.
        if (new_len != t->len && tail_len) memmove(t->src + edit_old_end, t->src + edit_new_end, tail_len);
        if (old_mid_len) memcpy(t->src + edit_start, saved, old_mid_len);
        if (saved != stack_saved) free(saved);
        if (!copy) { ts_parser_reset(g->parser); ts_tree_delete(old); return 0; }
        out[0] = (uint32_t)edit_start;
        out[1] = (uint32_t)edit_new_end;
        return start_late(g, t, old, copy, new_len, from, to, (uint32_t)edit_start, (uint32_t)edit_old_end, began);
    }
    if (saved != stack_saved) free(saved);
    widen(old, tree, new_len, &from, &to);
    ts_tree_delete(old);
    ts_tree_delete(t->tree);
    free(t->found.out);
    t->found = (Found){0};
    t->tree = tree;
    t->len = new_len;
    t->from = t->to = 0;
    t->took = now_ms() - began;
    out[0] = from;
    out[1] = to;
    return 1;
}

// Writes (start, end, capture) triples for the captures that touch bytes `from..to` of a held
// text, in document order. Returns how many there were; when that is more than cap/3 the rest
// were dropped, so call again.
size_t yc_ts_captures(uint32_t text, uint32_t from, uint32_t to, uint32_t *out, size_t cap) {
    Held *t = held_at(text);
    Grammar *g = t ? grammar_at(t->grammar) : NULL;
    if (!g || !g->query || !t->tree) return 0;
    Found *f = &t->found;
    if (!f->out || f->from != from || f->to != to) return captures_in(g, t->tree, t->src, from, to, out, cap, NULL);
    size_t n = f->n;
    if (n * 3 <= cap) {
        memcpy(out, f->out, n * 3 * sizeof(*out));
        free(f->out);
        *f = (Found){0};
    }
    return n;
}

// ---- Reading a project's symbols, on threads of their own

// One file to read. The same struct comes back with what was found.
typedef struct Job {
    struct Job *next;
    uint32_t owner, id, grammar;
    char *path;
    char *found;  // a line for each symbol: capture, row, byte column and name
    size_t len, cap;
} Job;

typedef struct { Job *first, *last; } Queue;

static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_some = PTHREAD_COND_INITIALIZER;
static Queue g_todo, g_done;
static uint32_t g_workers = 0, g_owners = 0;
// Owners that closed: what a worker still finds for one is thrown away. Guarded by g_lock.
static uint32_t *g_closed = NULL, g_closed_len = 0;

static void put(Queue *q, Job *j) {
    j->next = NULL;
    if (q->last) q->last->next = j; else q->first = j;
    q->last = j;
}

static void job_free(Job *j) { free(j->path); free(j->found); free(j); }

static void remove_owner(Queue *q, uint32_t owner) {
    Job *j = q->first;
    q->first = q->last = NULL;
    while (j) {
        Job *next = j->next;
        if (j->owner == owner) job_free(j); else put(q, j);
        j = next;
    }
}

static void add(Job *j, const void *p, size_t n) {
    if (j->len + n > j->cap) {
        size_t cap = (j->len + n) * 2;
        j->found = ts_take_more(j->found, cap);
        j->cap = cap;
    }
    memcpy(j->found + j->len, p, n);
    j->len += n;
}

// Generated files are often bigger than this, and rarely what anyone looks for.
#define MOST_BYTES 1000000

static uint8_t *read_file(const char *path, size_t *len) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    uint8_t *b = NULL;
    if (fseek(f, 0, SEEK_END) == 0) {
        long n = ftell(f);
        rewind(f);
        if (n > 0 && n <= MOST_BYTES && (b = ts_take((size_t)n))) *len = fread(b, 1, (size_t)n, f);
    }
    fclose(f);
    return b;
}

static int word_byte(uint8_t c) { return c == '_' || c > 127 || (c >= '0' && c <= '9') || ((c | 32) >= 'a' && (c | 32) <= 'z'); }

// Everything it takes comes from the thread's arena, and goes with it.
static void run_job(Job *j, Grammar *g) {
    if (!g->has_decl || !g->decl_query || !g->decl_kind) return;
    size_t len = 0;
    uint8_t *src = read_file(j->path, &len);
    if (!src) return;
    TSParser *parser = ts_parser_new();
    TSQueryCursor *cursor = ts_query_cursor_new();
    TSTree *tree = ts_parser_set_language(parser, g->lang) ? ts_parser_parse_string(parser, NULL, (const char *)src, (uint32_t)len) : NULL;
    if (tree) {
        ts_query_cursor_exec(cursor, g->decl_query, ts_tree_root_node(tree));
        TSQueryMatch m;
        uint32_t ci = 0;
        while (ts_query_cursor_next_capture(cursor, &m, &ci)) {
            uint32_t idx = m.captures[ci].index;
            uint8_t dk = g->decl_kind[idx];
            if (!dk || !predicates_hold(g, &m, src)) continue;
            TSNode node = m.captures[ci].node;
            TSPoint at = ts_node_start_point(node);
            uint32_t a = ts_node_start_byte(node), b = ts_node_end_byte(node);
            if (memchr(src + a, '\n', b - a)) continue;
            // `fn Queue.push` declares all of `Queue.push`; its first word alone is captured.
            if (dk == 2) {
                while (b + 1 < len && src[b] == '.' && word_byte(src[b + 1])) for (b++; b < len && word_byte(src[b]);) b++;
            }
            char head[48];
            int k = snprintf(head, sizeof(head), "%u %u %u ", idx, at.row, at.column);
            add(j, head, (size_t)k);
            add(j, src + a, b - a);
            add(j, "\n", 1);
        }
    }
    // The grammar's own scanner has memory of its own.
    ts_parser_delete(parser);
    // What was found outlives the arena.
    char *found = j->len ? malloc(j->len) : NULL;
    if (found) memcpy(found, j->found, j->len); else j->len = 0;
    j->found = found;
}

static void *worker(void *unused) {
    (void)unused;
    pthread_mutex_lock(&g_lock);
    for (;;) {
        while (!g_todo.first) {
            arena_clear(&t_arena, 0);
            pthread_cond_wait(&g_some, &g_lock);
        }
        Job *j = g_todo.first;
        g_todo.first = j->next;
        if (!g_todo.first) g_todo.last = NULL;
        // A copy: the table's slot is filled before a job can name it, and never changes after.
        Grammar g = g_table[j->grammar - 1];
        pthread_mutex_unlock(&g_lock);
        t_arena.on = true;
        run_job(j, &g);
        t_arena.on = false;
        arena_clear(&t_arena, MOST_KEPT);
        pthread_mutex_lock(&g_lock);
        bool closed = false;
        for (uint32_t i = 0; i < g_closed_len; i++) closed |= g_closed[i] == j->owner;
        if (closed) job_free(j); else put(&g_done, j);
    }
    return NULL;
}

// An editor's own share of the workers. The threads start with the first.
uint32_t yc_ts_crew(void) {
    pthread_mutex_lock(&g_lock);
    if (g_workers == 0) {
        long cores = sysconf(_SC_NPROCESSORS_ONLN);
        // One core stays free for the window.
        uint32_t want = cores <= 2 ? 1 : cores > 8 ? 7 : (uint32_t)cores - 1;
        pthread_attr_t attr;
        pthread_attr_init(&attr);
        pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
        pthread_attr_setstacksize(&attr, 4u << 20);
        for (uint32_t i = 0; i < want; i++) {
            pthread_t t;
            if (pthread_create(&t, &attr, worker, NULL) == 0) g_workers++;
        }
        pthread_attr_destroy(&attr);
    }
    uint32_t owner = g_workers ? ++g_owners : 0;
    pthread_mutex_unlock(&g_lock);
    return owner;
}

void yc_ts_dismiss(uint32_t owner) {
    pthread_mutex_lock(&g_lock);
    remove_owner(&g_todo, owner);
    remove_owner(&g_done, owner);
    uint32_t *more = realloc(g_closed, (g_closed_len + 1) * sizeof(uint32_t));
    if (more) { g_closed = more; g_closed[g_closed_len++] = owner; }
    pthread_mutex_unlock(&g_lock);
}

// Asks for the symbols of the file at `path`. Returns 1, or 0 when it can't be done.
uint32_t yc_ts_ask(uint32_t owner, uint32_t h, uint32_t id, const char *path) {
    Grammar *g = grammar_at(h);
    if (!g || !g->query || owner == 0) return 0;
    Job *j = calloc(1, sizeof(Job));
    if (!j) return 0;
    *j = (Job){.owner = owner, .id = id, .grammar = h, .path = strdup(path)};
    if (!j->path) { free(j); return 0; }
    pthread_mutex_lock(&g_lock);
    put(&g_todo, j);
    pthread_cond_signal(&g_some);
    pthread_mutex_unlock(&g_lock);
    return 1;
}

// Takes one answer: its size goes to size[1] and its id to size[0]. Returns 0 when none waits,
// 2 when it doesn't fit in `out` and stays, and 1 when it was copied.
uint32_t yc_ts_answer(uint32_t owner, uint32_t *size, size_t size_len, uint8_t *out, size_t cap) {
    if (size_len < 2) return 0;
    pthread_mutex_lock(&g_lock);
    Job *before = NULL, *j = g_done.first;
    while (j && j->owner != owner) { before = j; j = j->next; }
    uint32_t got = 0;
    if (j) {
        size[0] = j->id;
        size[1] = (uint32_t)j->len;
        got = 2;
        if (j->len <= cap) {
            if (j->len) memcpy(out, j->found, j->len);
            if (before) before->next = j->next; else g_done.first = j->next;
            if (g_done.last == j) g_done.last = before;
            job_free(j);
            got = 1;
        }
    }
    pthread_mutex_unlock(&g_lock);
    return got;
}

static void *give_back(void *arg) {
    (void)arg;
#if defined(__APPLE__)
    malloc_zone_pressure_relief(NULL, 0);
#elif defined(__GLIBC__)
    malloc_trim(0);
#endif
    return NULL;
}

// Returns memory that is free, but kept by the allocator, to the system. Doesn't wait for it.
void yc_ts_tidy(void) {
    pthread_t thread;
    if (pthread_create(&thread, NULL, give_back, NULL) == 0) pthread_detach(thread);
}

#if defined(__APPLE__)
#include <dlfcn.h>
typedef struct { double w, h; } Size;
typedef void *(*Send)(void *, void *);
typedef void *(*SendAt)(void *, void *, unsigned long);
typedef signed char (*SendIs)(void *, void *, void *);
typedef unsigned long (*SendCount)(void *, void *);
typedef Size (*SendSize)(void *, void *);
typedef void (*SendSet)(void *, void *, Size);
typedef void (*SendFlag)(void *, void *, signed char);

static void *g_send;
static void *(*g_sel)(const char *);

typedef void (*SendCountTo)(void *, void *, unsigned long);
typedef void (*SendFloat)(void *, void *, float);

// Lets every window's layer keep `most` frames, and drops those it has if `drop` is set.
static void frames_of(void *view, void *metal, int depth, unsigned long most, int drop) {
    if (!view || depth > 6) return;
    void *layer = ((Send)g_send)(view, g_sel("layer"));
    if (layer && ((SendIs)g_send)(layer, g_sel("isKindOfClass:"), metal)) {
        if (drop >= 0) ((SendCountTo)g_send)(layer, g_sel("setMaximumDrawableCount:"), most);
        Size size = ((SendSize)g_send)(layer, g_sel("drawableSize"));
        if (drop > 0 && size.w > 2 && size.h > 2) {
            // The layer lets go of the frames it keeps for later when their size changes. macOS still
            // counts them until it next puts the window together, and a change of opacity too small to
            // see has it do that. Nothing less was found to: not the size alone, nor a redraw.
            Size other = { size.w - 1, size.h };
            ((SendSet)g_send)(layer, g_sel("setDrawableSize:"), other);
            ((SendSet)g_send)(layer, g_sel("setDrawableSize:"), size);
            ((SendFloat)g_send)(layer, g_sel("setOpacity:"), 0.9999f);
        }
        if (drop < 0) ((SendFloat)g_send)(layer, g_sel("setOpacity:"), 1.0f);
    }
    void *views = ((Send)g_send)(view, g_sel("subviews"));
    unsigned long n = views ? ((SendCount)g_send)(views, g_sel("count")) : 0;
    for (unsigned long i = 0; i < n; i++) frames_of(((SendAt)g_send)(views, g_sel("objectAtIndex:"), i), metal, depth + 1, most, drop);
}

static void frames_all(unsigned long most, int drop) {
    if (!g_send) {
        g_sel = (void *(*)(const char *))dlsym(RTLD_DEFAULT, "sel_registerName");
        g_send = dlsym(RTLD_DEFAULT, "objc_msgSend");
    }
    void *(*class_of)(const char *) = (void *(*)(const char *))dlsym(RTLD_DEFAULT, "objc_getClass");
    if (!g_send || !g_sel || !class_of) return;
    void *metal = class_of("CAMetalLayer"), *app = class_of("NSApplication"), *move = class_of("CATransaction");
    if (!metal || !app || !move) return;
    ((Send)g_send)(move, g_sel("begin"));
    ((SendFlag)g_send)(move, g_sel("setDisableActions:"), 1);
    void *windows = ((Send)g_send)(((Send)g_send)(app, g_sel("sharedApplication")), g_sel("windows"));
    unsigned long n = windows ? ((SendCount)g_send)(windows, g_sel("count")) : 0;
    for (unsigned long i = 0; i < n; i++) {
        void *window = ((SendAt)g_send)(windows, g_sel("objectAtIndex:"), i);
        frames_of(((Send)g_send)(window, g_sel("contentView")), metal, 0, most, drop);
    }
    ((Send)g_send)(move, g_sel("commit"));
}

// Makes the windows opaque again, once macOS has let go of the frames.
static void frames_done(void *none) { (void)none; frames_all(0, -1); }
#endif

// A Mac window keeps up to three frames as large as itself, 20 MB each on a Retina laptop. Three are
// for what moves at every refresh of the screen; anything slower does as well with two. `most` is how
// many to keep from now on, 2 or 3. With `drop`, those that aren't on the screen go at once, and the
// next one to be drawn makes its own. For the main thread.
void yc_ts_frames(uint32_t most, uint32_t drop) {
    (void)most; (void)drop;
#if defined(__APPLE__)
    if (most < 2 || most > 3) return;
    frames_all(most, drop ? 1 : 0);
    if (!drop) return;
    unsigned long long (*time)(unsigned long long, long long) = (unsigned long long (*)(unsigned long long, long long))dlsym(RTLD_DEFAULT, "dispatch_time");
    void (*after)(unsigned long long, void *, void *, void (*)(void *)) = (void (*)(unsigned long long, void *, void *, void (*)(void *)))dlsym(RTLD_DEFAULT, "dispatch_after_f");
    void *queue = dlsym(RTLD_DEFAULT, "_dispatch_main_q");
    if (time && after && queue) after(time(0, 2000000000ll), queue, 0, frames_done);
#endif
}

// Brings the program `pid` in front, as clicking its window would. For the main thread of the one in front.
uint32_t yc_ts_front(uint64_t pid) {
    (void)pid;
#if defined(__APPLE__)
    void *(*sel)(const char *) = (void *(*)(const char *))dlsym(RTLD_DEFAULT, "sel_registerName");
    void *(*class_of)(const char *) = (void *(*)(const char *))dlsym(RTLD_DEFAULT, "objc_getClass");
    void *send = dlsym(RTLD_DEFAULT, "objc_msgSend");
    if (!sel || !class_of || !send) return 0;
    void *running = class_of("NSRunningApplication"), *app = class_of("NSApplication");
    if (!running || !app) return 0;
    void *other = ((void *(*)(void *, void *, int))send)(running, sel("runningApplicationWithProcessIdentifier:"), (int)pid);
    if (!other) return 0;
    // From macOS 14 on, the one in front has to let another take over.
    ((void (*)(void *, void *, void *))send)(((Send)send)(app, sel("sharedApplication")), sel("yieldActivationToApplication:"), other);
    return ((signed char (*)(void *, void *, unsigned long))send)(other, sel("activateWithOptions:"), 1) ? 1 : 0;
#else
    return 0;
#endif
}
