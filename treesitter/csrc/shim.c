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

// Parses `src` and writes (start, end, capture) triples in document order. Returns how many
// triples there were; when that is more than cap/3 the rest were dropped, so call again.
size_t yc_ts_highlight(uint32_t h, const uint8_t *src, size_t len, uint32_t *out, size_t cap) {
    Grammar *g = grammar_at(h);
    if (!g || !g->query || len > UINT32_MAX) return 0;
    TSTree *tree = ts_parser_parse_string(g->parser, NULL, (const char *)src, (uint32_t)len);
    if (!tree) return 0;
    TSQueryCursor *c = ts_query_cursor_new();
    ts_query_cursor_exec(c, g->query, ts_tree_root_node(tree));
    TSQueryMatch m;
    uint32_t ci = 0;
    size_t n = 0;
    while (ts_query_cursor_next_capture(c, &m, &ci)) {
        if (!predicates_hold(g, &m, src)) continue;
        TSNode node = m.captures[ci].node;
        if ((n + 1) * 3 <= cap) {
            out[n * 3] = ts_node_start_byte(node);
            out[n * 3 + 1] = ts_node_end_byte(node);
            out[n * 3 + 2] = m.captures[ci].index;
        }
        n++;
    }
    ts_query_cursor_delete(c);
    ts_tree_delete(tree);
    return n;
}
