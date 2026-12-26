(comment) @comment
[(interpreted_string_literal) (raw_string_literal) (rune_literal)] @string
[(int_literal) (float_literal) (imaginary_literal)] @number
[(true) (false) (nil)] @keyword
["else" "if" "range" "with" "end" "template" "define" "block" "break" "continue"] @keyword
["{{" "}}" "{{-" "-}}" "|" ":="] @attribute
(variable) @const
[(field) (field_identifier)] @prop
(function_call function: (identifier) @func.builtin)
(define_action name: (_) @decl.func)
