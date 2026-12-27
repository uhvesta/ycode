[(line_comment) (block_comment)] @comment
((block_comment) @doc (#match? @doc "^/[*][*]"))
(string_literal) @string
(character_literal) @character
[(decimal_integer_literal) (hex_integer_literal) (octal_integer_literal) (binary_integer_literal) (decimal_floating_point_literal) (hex_floating_point_literal)] @number
["abstract" "assert" "break" "case" "catch" "class" "continue" "default" "do" "else" "enum" "extends" "final" "finally" "for" "if" "implements" "import" "instanceof" "interface" "@interface" "native" "new" "non-sealed" "package" "permits" "private" "protected" "public" "record" "return" "sealed" "static" "strictfp" "switch" "synchronized" "throw" "throws" "transient" "try" "volatile" "when" "while" "yield"] @keyword
[(this) (super) (true) (false) (null_literal)] @keyword
[(void_type) (boolean_type) (integral_type) (floating_point_type)] @type.builtin
((type_identifier) @keyword (#eq? @keyword "var"))
(type_identifier) @type
((type_identifier) @type.builtin (#any-of? @type.builtin "String" "Object" "Integer" "Long" "Double" "Boolean" "List" "Map" "Set" "HashMap" "ArrayList" "Optional" "Override" "Duration" "Instant" "Clock" "Exception" "Runnable" "Function" "Supplier" "Predicate" "Comparator" "ConcurrentHashMap" "ConcurrentMap" "AtomicLong" "ExecutorService" "Executors" "Objects" "Stream" "Collectors"))
((type_identifier) @keyword (#eq? @keyword "var"))
(field_access field: (identifier) @prop)
((field_access object: (identifier) @type) (#match? @type "^[A-Z][a-z]"))
(method_invocation name: (identifier) @func)
((method_invocation object: (identifier) @type) (#match? @type "^[A-Z][a-z]"))
(escape_sequence) @character
(annotation "@" @attribute name: (_) @type.builtin)
(marker_annotation "@" @attribute name: (_) @type.builtin)
(element_value_pair key: (identifier) @func.builtin)
(package_declaration (_) @type.builtin)
(import_declaration (_) @type.builtin)
((import_declaration (scoped_identifier name: (identifier) @type)) (#match? @type "^[A-Z]"))
; Who can reach a thing stands out from the rest of what is said about it.
(modifiers ["abstract" "default" "final" "native" "non-sealed" "sealed" "static" "strictfp" "synchronized" "transient" "volatile"] @attribute)
((switch_label (identifier) @keyword) (#eq? @keyword "default"))
((method_reference . (identifier) @type) (#match? @type "^[A-Z]"))
(method_reference (identifier) @func .)
; A field is coloured where the file uses one that it declares, unless a local has its name too.
(field_declaration declarator: (variable_declarator name: (identifier) @field.name))
(record_declaration parameters: (formal_parameters (formal_parameter name: (identifier) @field.name)))
(local_variable_declaration declarator: (variable_declarator name: (identifier) @local.name))
(method_declaration parameters: (formal_parameters (formal_parameter name: (identifier) @local.name)))
(enhanced_for_statement name: (identifier) @local.name)
(catch_formal_parameter name: (identifier) @local.name)
(lambda_expression parameters: (identifier) @local.name)
(inferred_parameters (identifier) @local.name)
(resource name: (identifier) @local.name)
(method_invocation object: (identifier) @field)
(field_access object: (identifier) @field)
(array_access array: (identifier) @field)
(argument_list (identifier) @field)
(assignment_expression left: (identifier) @field)
(binary_expression (identifier) @field)
(parenthesized_expression (identifier) @field)
(return_statement (identifier) @field)
(unary_expression (identifier) @field)
(update_expression (identifier) @field)
((identifier) @const (#match? @const "^[A-Z][A-Z0-9_]+$"))
(class_declaration name: (identifier) @decl.class)
(record_declaration name: (identifier) @decl.struct)
(interface_declaration name: (identifier) @decl.protocol)
(enum_declaration name: (identifier) @decl.enum)
(enum_constant name: (identifier) @decl.case)
(constructor_declaration name: (identifier) @decl.method)
(method_declaration name: (identifier) @decl.method)
(field_declaration declarator: (variable_declarator name: (identifier) @decl.prop))
((method_invocation name: (identifier) @_f arguments: (argument_list . (string_literal) @holes.percent)) (#any-of? @_f "format" "printf"))
((method_invocation object: (string_literal) @holes.percent name: (identifier) @_f) (#eq? @_f "formatted"))
