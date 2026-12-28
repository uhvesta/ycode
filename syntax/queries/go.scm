; Captures are Xcode's token classes; when two match the same text, the later pattern wins.
(comment) @comment
((comment) @doc (#match? @doc "^// ?[A-Z][A-Za-z]+ (is|are|returns|holds|runs|serves|adds|makes|keeps|reports|[a-z]+s) "))
[(interpreted_string_literal) (raw_string_literal)] @string
(rune_literal) @character
[(int_literal) (float_literal) (imaginary_literal)] @number
["break" "case" "chan" "const" "continue" "default" "defer" "else" "fallthrough" "for" "func" "go" "goto" "if" "import" "interface" "map" "package" "range" "return" "select" "struct" "switch" "type" "var"] @keyword
[(true) (false) (nil) (iota)] @keyword
(type_identifier) @type
((type_identifier) @type.builtin (#any-of? @type.builtin "any" "bool" "byte" "comparable" "complex128" "complex64" "error" "float32" "float64" "int" "int16" "int32" "int64" "int8" "rune" "string" "uint" "uint16" "uint32" "uint64" "uint8" "uintptr"))
(field_identifier) @prop
(escape_sequence) @character
(field_declaration tag: (_) @attribute)
(keyed_element . (literal_element (identifier) @prop))
((identifier) @const (#match? @const "^(Err|err)[A-Z]"))
; A package is coloured where the file uses one that it imports.
(import_spec path: (interpreted_string_literal) @module.path)
(import_spec name: (package_identifier) @module.name)
(selector_expression operand: (identifier) @module)
(call_expression function: (identifier) @func)
((call_expression function: (identifier) @func.builtin) (#any-of? @func.builtin "append" "cap" "clear" "close" "copy" "delete" "len" "make" "max" "min" "new" "panic" "print" "println" "recover"))
(call_expression function: (selector_expression field: (field_identifier) @func))
(package_identifier) @type.builtin
(function_declaration name: (identifier) @decl.func)
(method_declaration name: (field_identifier) @decl.method)
(method_elem name: (field_identifier) @decl.method)
(type_spec name: (type_identifier) @decl.type)
(type_spec name: (type_identifier) @decl.struct type: (struct_type))
(type_spec name: (type_identifier) @decl.protocol type: (interface_type))
(field_declaration name: (field_identifier) @decl.prop)
(const_spec name: (identifier) @decl.const)
(source_file (var_declaration (var_spec name: (identifier) @decl.const)))
; What a program does later or elsewhere stands out, and passing an error on steps back.
["go" "defer" "chan" "select" "<-"] @macro
(method_declaration receiver: (parameter_list (parameter_declaration name: (identifier) @quiet)))
((identifier) @quiet (#eq? @quiet "err"))
(if_statement "if" @quiet condition: (binary_expression left: (identifier) @_e "!=" @quiet right: (nil) @quiet) (#eq? @_e "err"))
((call_expression function: [(identifier) @_f (selector_expression field: (field_identifier) @_f)] arguments: (argument_list [(interpreted_string_literal) (raw_string_literal)] @holes.percent)) (#match? @_f "f$"))
