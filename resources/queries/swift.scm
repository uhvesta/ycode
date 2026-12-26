[(comment) (multiline_comment)] @comment
((comment) @doc (#match? @doc "^///"))
((comment) @mark (#match? @mark "^// (MARK|TODO|FIXME):"))
[(line_string_literal) (multi_line_string_literal) (raw_string_literal)] @string
(interpolated_expression) @plain
[(integer_literal) (hex_literal) (oct_literal) (bin_literal) (real_literal)] @number
["func" "deinit" "protocol" "extension" "indirect" "some" "any" "didSet" "willSet" "subscript" "let" "var" "enum" "struct" "class" "actor" "typealias" "async" "await" "import" "init" "if" "switch" "case" "guard" "for" "while" "repeat" "continue" "break" "in" "return" "do" "get" "set"] @keyword
((simple_identifier) @keyword (#eq? @keyword "defer"))
[(throws) (where_keyword) (else) (as_operator) (catch_keyword) (default_keyword) (self_expression) (super_expression) (visibility_modifier) (member_modifier) (function_modifier) (property_modifier) (parameter_modifier) (inheritance_modifier) (mutation_modifier) (boolean_literal)] @keyword
[(try_operator) (nil_literal) (throw_keyword)] @keyword
(type_identifier) @type
((type_identifier) @type.builtin (#any-of? @type.builtin "String" "Int" "Double" "Float" "Bool" "Array" "Dictionary" "Set" "Optional" "Error" "URL" "Data" "Date" "UUID" "Void" "Any" "Sendable" "Codable" "Equatable" "Hashable" "Identifiable" "Duration" "ContinuousClock" "Task" "View" "AsyncStream" "Result" "Never" "Self"))
((simple_identifier) @type (#match? @type "^[A-Z][a-zA-Z]+$"))
((simple_identifier) @type.builtin (#any-of? @type.builtin "Task" "URLSession" "JSONDecoder" "Date" "UUID" "ContinuousClock" "Foundation" "Set" "Array"))
(navigation_expression (navigation_suffix (simple_identifier) @prop))
(call_expression (simple_identifier) @func (call_suffix (value_arguments "(")))
(call_expression (simple_identifier) @func (call_suffix (lambda_literal)))
(call_expression (navigation_expression (navigation_suffix (simple_identifier) @func)))
((call_expression (simple_identifier) @type) (#match? @type "^[A-Z]"))
((call_expression (simple_identifier) @type.builtin) (#any-of? @type.builtin "Task" "URLSession" "JSONDecoder" "Date" "UUID" "ContinuousClock" "Set" "Array"))
(value_argument name: (value_argument_label (simple_identifier) @func))
(attribute) @attribute
(function_declaration name: (simple_identifier) @decl.func)
(class_body (function_declaration name: (simple_identifier) @decl.method))
(protocol_function_declaration name: (simple_identifier) @decl.method)
(class_declaration name: (type_identifier) @decl.class)
(class_declaration "struct" name: (type_identifier) @decl.struct)
(class_declaration "enum" name: (type_identifier) @decl.enum)
(class_declaration "extension" name: (user_type (type_identifier) @decl.ext))
(protocol_declaration name: (type_identifier) @decl.protocol)
(typealias_declaration name: (type_identifier) @decl.type)
(class_body (property_declaration (pattern (simple_identifier) @decl.prop)))
(enum_entry name: (simple_identifier) @decl.case)

((call_expression (simple_identifier) @keyword) (#eq? @keyword "defer"))
