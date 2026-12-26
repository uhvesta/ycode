// The one piece of C in ycode: loads tree-sitter grammars from shared libraries and runs a
// highlight query over a buffer. Everything above this file is Blood.
#include <dlfcn.h>
#include <regex.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <tree_sitter/api.h>

typedef struct {
    const TSLanguage *lang;
    TSParser *parser;
    TSQuery *query;
    regex_t *regex;      // one slot per query string, compiled on first use
    uint8_t *regex_set;  // 0 = not tried, 1 = compiled, 2 = invalid
} Grammar;

#define MAX_GRAMMARS 128
static Grammar g_table[MAX_GRAMMARS];
static uint32_t g_len = 0;

static Grammar *grammar_at(uint32_t h) { return h == 0 || h > g_len ? NULL : &g_table[h - 1]; }

// Loads `symbol` (such as tree_sitter_go) from `path`. Returns a handle, or 0.
uint32_t yc_ts_load(const char *path, const char *symbol) {
    if (g_len >= MAX_GRAMMARS) return 0;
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
    g_table[g_len] = (Grammar){.lang = lang, .parser = p};
    return ++g_len;
}

// Compiles a highlight query. Returns -1 on success, else the byte offset of the error.
int64_t yc_ts_set_query(uint32_t h, const uint8_t *src, size_t len) {
    Grammar *g = grammar_at(h);
    if (!g) return 0;
    uint32_t at = 0;
    TSQueryError err = TSQueryErrorNone;
    TSQuery *q = ts_query_new(g->lang, (const char *)src, (uint32_t)len, &at, &err);
    if (!q) return (int64_t)at;
    uint32_t n = ts_query_string_count(q);
    g->query = q;
    g->regex = calloc(n ? n : 1, sizeof(regex_t));
    g->regex_set = calloc(n ? n : 1, 1);
    if (!g->regex || !g->regex_set) return 0;
    return -1;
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
    if (g->regex_set[str_id] == 0) {
        uint32_t len = 0;
        const char *pat = ts_query_string_value_for_id(g->query, str_id, &len);
        g->regex_set[str_id] = regcomp(&g->regex[str_id], pat, REG_EXTENDED | REG_NOSUB) == 0 ? 1 : 2;
    }
    if (g->regex_set[str_id] != 1) return false;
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

// A text that stays parsed between edits, so an edit costs what it touches.
typedef struct {
    TSTree *tree;
    uint8_t *src;
    size_t len;
    uint32_t grammar;
    bool used;
} Held;

static Held *g_held = NULL;
static uint32_t g_held_len = 0;

static Held *held_at(uint32_t t) { return t == 0 || t > g_held_len || !g_held[t - 1].used ? NULL : &g_held[t - 1]; }

static void forget(Held *t) {
    if (t->tree) ts_tree_delete(t->tree);
    free(t->src);
    t->tree = NULL;
    t->src = NULL;
    t->len = 0;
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

static TSPoint point_at(const uint8_t *src, size_t at) {
    TSPoint p = {0, 0};
    const uint8_t *from = src, *end = src + at, *nl;
    while (from < end && (nl = memchr(from, '\n', (size_t)(end - from)))) {
        p.row++;
        from = nl + 1;
    }
    p.column = (uint32_t)(end - from);
    return p;
}

// Rows to recolour around an edit. A query can colour one node by what its neighbour says, so
// the nodes around the edit are redone too, up to this many rows.
#define AROUND 120

// Parses `src`, which replaces what `text` held. `out` gets the bytes whose captures may differ.
// Returns 1 when that is part of the text, 2 when it is all of it, and 0 on failure.
uint32_t yc_ts_update(uint32_t h, uint32_t text, const uint8_t *src, size_t len, uint32_t *out, size_t cap) {
    Grammar *g = grammar_at(h);
    Held *t = held_at(text);
    if (!g || !t || cap < 2 || len > UINT32_MAX) return 0;
    if (t->grammar != h) forget(t);
    uint8_t *copy = malloc(len ? len : 1);
    if (!copy) return 0;
    memcpy(copy, src, len);
    uint32_t from = 0, to = (uint32_t)len;
    TSTree *old = t->tree;
    if (old) {
        size_t n = len < t->len ? len : t->len, a = 0, z = 0;
        while (a + 4096 <= n && memcmp(src + a, t->src + a, 4096) == 0) a += 4096;
        while (a < n && src[a] == t->src[a]) a++;
        while (z + 4096 <= n - a && memcmp(src + len - z - 4096, t->src + t->len - z - 4096, 4096) == 0) z += 4096;
        while (z < n - a && src[len - 1 - z] == t->src[t->len - 1 - z]) z++;
        TSInputEdit e = {
            .start_byte = (uint32_t)a, .old_end_byte = (uint32_t)(t->len - z), .new_end_byte = (uint32_t)(len - z),
            .start_point = point_at(src, a), .old_end_point = point_at(t->src, t->len - z), .new_end_point = point_at(src, len - z),
        };
        ts_tree_edit(old, &e);
        from = e.start_byte;
        to = e.new_end_byte;
    }
    TSTree *tree = ts_parser_parse_string(g->parser, old, (const char *)src, (uint32_t)len);
    if (!tree) { free(copy); return 0; }
    if (old) {
        uint32_t n = 0;
        TSRange *r = ts_tree_get_changed_ranges(old, tree, &n);
        for (uint32_t i = 0; i < n; i++) {
            if (r[i].start_byte < from) from = r[i].start_byte;
            if (r[i].end_byte > to) to = r[i].end_byte;
        }
        free(r);
        TSNode node = ts_node_descendant_for_byte_range(ts_tree_root_node(tree), from, to);
        while (!ts_node_is_null(node) && ts_node_end_point(node).row - ts_node_start_point(node).row <= AROUND) {
            if (ts_node_start_byte(node) < from) from = ts_node_start_byte(node);
            if (ts_node_end_byte(node) > to) to = ts_node_end_byte(node);
            node = ts_node_parent(node);
        }
        if (to > len) to = (uint32_t)len;
    }
    uint32_t kind = old ? 1 : 2;
    forget(t);
    *t = (Held){.tree = tree, .src = copy, .len = len, .grammar = h, .used = true};
    out[0] = from;
    out[1] = to;
    return kind;
}

// Writes (start, end, capture) triples for the captures that touch bytes `from..to` of a held
// text, in document order. Returns how many there were; when that is more than cap/3 the rest
// were dropped, so call again.
size_t yc_ts_captures(uint32_t text, uint32_t from, uint32_t to, uint32_t *out, size_t cap) {
    Held *t = held_at(text);
    Grammar *g = t ? grammar_at(t->grammar) : NULL;
    if (!g || !g->query || !t->tree) return 0;
    TSQueryCursor *c = ts_query_cursor_new();
    ts_query_cursor_set_byte_range(c, from, to);
    ts_query_cursor_exec(c, g->query, ts_tree_root_node(t->tree));
    TSQueryMatch m;
    uint32_t ci = 0;
    size_t n = 0;
    while (ts_query_cursor_next_capture(c, &m, &ci)) {
        TSNode node = m.captures[ci].node;
        uint32_t a = ts_node_start_byte(node), b = ts_node_end_byte(node);
        if (b <= from || a >= to || !predicates_hold(g, &m, t->src)) continue;
        if ((n + 1) * 3 <= cap) {
            out[n * 3] = a;
            out[n * 3 + 1] = b;
            out[n * 3 + 2] = m.captures[ci].index;
        }
        n++;
    }
    ts_query_cursor_delete(c);
    return n;
}
