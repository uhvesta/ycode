(comment) @comment
[(string_literal) (system_lib_string)] @string
(char_literal) @character
(number_literal) @number
["break" "case" "const" "continue" "default" "do" "else" "enum" "extern" "for" "goto" "if" "inline" "register" "return" "sizeof" "static" "struct" "switch" "typedef" "union" "volatile" "while"] @keyword
["#define" "#include" "#if" "#ifdef" "#ifndef" "#else" "#elif" "#endif"] @preprocessor
[(true) (false) (null)] @keyword
(primitive_type) @keyword
(type_identifier) @type
(field_identifier) @prop
(call_expression function: (identifier) @func)
((identifier) @macro (#match? @macro "^[A-Z][A-Z0-9_]+$"))
(function_declarator declarator: (identifier) @decl.func)
(struct_specifier name: (type_identifier) @decl.struct body: (_))
(enum_specifier name: (type_identifier) @decl.enum body: (_))
(type_definition declarator: (type_identifier) @decl.type)
(preproc_def name: (identifier) @decl.const)
((call_expression function: (identifier) @_f arguments: (argument_list (string_literal) @holes.percent)) (#match? @_f "(printf|scanf)$"))
