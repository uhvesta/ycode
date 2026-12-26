[(line_comment) (block_comment)] @comment
((block_comment) @doc (#match? @doc "^/[*][*]"))
(string_literal) @string
(character_literal) @character
[(decimal_integer_literal) (hex_integer_literal) (octal_integer_literal) (binary_integer_literal) (decimal_floating_point_literal) (hex_floating_point_literal)] @number
["abstract" "assert" "break" "case" "catch" "class" "continue" "default" "do" "else" "enum" "extends" "final" "finally" "for" "if" "implements" "import" "instanceof" "interface" "@interface" "native" "new" "non-sealed" "package" "permits" "private" "protected" "public" "record" "return" "sealed" "static" "strictfp" "switch" "synchronized" "throw" "throws" "transient" "try" "volatile" "when" "while" "yield"] @keyword
[(this) (super) (true) (false) (null_literal) (void_type) (boolean_type) (integral_type) (floating_point_type)] @keyword
((type_identifier) @keyword (#eq? @keyword "var"))
(type_identifier) @type
((type_identifier) @type.builtin (#any-of? @type.builtin "String" "Object" "Integer" "Long" "Double" "Boolean" "List" "Map" "Set" "HashMap" "ArrayList" "Optional" "Override" "Duration" "Instant" "Clock" "Exception" "Runnable" "Function" "Supplier" "Predicate" "Comparator" "ConcurrentHashMap" "ConcurrentMap" "AtomicLong" "ExecutorService" "Executors" "Objects" "Stream" "Collectors"))
((type_identifier) @keyword (#eq? @keyword "var"))
(field_access field: (identifier) @prop)
((field_access object: (identifier) @type) (#match? @type "^[A-Z][a-z]"))
(method_invocation name: (identifier) @func)
((method_invocation object: (identifier) @type) (#match? @type "^[A-Z][a-z]"))
((identifier) @const (#match? @const "^[A-Z][A-Z0-9_]+$"))
(annotation name: (identifier) @attribute)
(marker_annotation) @attribute
(package_declaration (scoped_identifier) @plain)
(import_declaration (scoped_identifier) @plain)
(class_declaration name: (identifier) @decl.class)
(record_declaration name: (identifier) @decl.struct)
(interface_declaration name: (identifier) @decl.protocol)
(enum_declaration name: (identifier) @decl.enum)
(enum_constant name: (identifier) @decl.case)
(constructor_declaration name: (identifier) @decl.method)
(method_declaration name: (identifier) @decl.method)
(field_declaration declarator: (variable_declarator name: (identifier) @decl.prop))
