(comment) @comment
[(string_lit) (quoted_template) (heredoc_template)] @string
(template_interpolation) @plain
[(template_interpolation_start) (template_interpolation_end) (template_directive_start) (template_directive_end)] @keyword
(numeric_lit) @number
[(bool_lit) (null_lit)] @keyword
["for" "in" "if" "endif" "else" "endfor"] @keyword
(block . (identifier) @keyword)
(attribute . (identifier) @prop)
(object_elem key: (expression (variable_expr (identifier) @prop)))
(function_call (identifier) @func.builtin)
(get_attr (identifier) @prop)
((variable_expr (identifier) @keyword) (#any-of? @keyword "var" "local" "module" "data" "each" "count" "self" "path" "terraform"))
(block . (identifier) . (string_lit (template_literal) @decl.prop) . (block_start))
(block . (identifier) . (string_lit) . (string_lit (template_literal) @decl.struct) . (block_start))
