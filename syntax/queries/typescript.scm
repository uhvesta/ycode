(comment) @comment
((comment) @doc (#match? @doc "^/[*][*]"))
[(string) (template_string)] @string
(template_substitution) @plain
(template_substitution ["${" "}"] @character)
(regex) @string
(number) @number
["abstract" "as" "async" "await" "break" "case" "catch" "class" "const" "continue" "debugger" "declare" "default" "delete" "do" "else" "enum" "export" "extends" "finally" "for" "from" "function" "get" "if" "implements" "import" "in" "infer" "instanceof" "interface" "is" "keyof" "let" "namespace" "new" "of" "override" "private" "protected" "public" "readonly" "return" "satisfies" "set" "static" "switch" "throw" "try" "type" "typeof" "var" "void" "while" "yield"] @keyword
[(this) (super) (true) (false) (null) (undefined)] @keyword
(predefined_type) @type.builtin
(type_identifier) @type
((type_identifier) @type.builtin (#any-of? @type.builtin "Array" "Map" "Set" "Promise" "Record" "Partial" "Readonly" "ReadonlyMap" "ReadonlyArray" "Error" "Date" "RegExp" "AbortSignal" "AbortController" "Response" "Request" "AsyncIterable" "AsyncGenerator" "Iterable" "Pick" "Omit"))
(property_identifier) @prop
((identifier) @type (#match? @type "^[A-Z][A-Za-z0-9]*[a-z]"))
((identifier) @type.builtin (#any-of? @type.builtin "Array" "Map" "Set" "Promise" "Error" "Date" "Math" "JSON" "Object" "Number" "String" "AbortController" "Response" "console" "process"))
(call_expression function: (identifier) @func)
(call_expression function: (member_expression property: (property_identifier) @func))
((call_expression function: (identifier) @func.builtin) (#any-of? @func.builtin "fetch" "setTimeout" "clearTimeout" "setInterval" "parseInt" "parseFloat" "structuredClone" "queueMicrotask"))
(decorator) @attribute
(function_declaration name: (identifier) @decl.func)
(generator_function_declaration name: (identifier) @decl.func)
(method_definition name: (property_identifier) @decl.method)
(method_signature name: (property_identifier) @decl.method)
(class_declaration name: (type_identifier) @decl.class)
(abstract_class_declaration name: (type_identifier) @decl.class)
(interface_declaration name: (type_identifier) @decl.protocol)
(type_alias_declaration name: (type_identifier) @decl.type)
(enum_declaration name: (identifier) @decl.enum)
(property_signature name: (property_identifier) @decl.prop)
(public_field_definition name: (property_identifier) @decl.prop)
(program (export_statement (lexical_declaration (variable_declarator name: (identifier) @decl.const))))
(program (lexical_declaration (variable_declarator name: (identifier) @decl.const)))
(program (export_statement (lexical_declaration (variable_declarator name: (identifier) @decl.func value: (arrow_function)))))
(program (lexical_declaration (variable_declarator name: (identifier) @decl.func value: (arrow_function))))
