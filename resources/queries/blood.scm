[(line_comment) (shebang)] @comment
(doc_comment) @doc
[(string) (raw_string) (block_string) (bytes_string) (c_string)] @string
[(string_dollar) (interpolation_name)] @plain
(char) @character
(number) @number
[(boolean) (visibility) (self) (self_type)] @keyword
["namespace" "struct" "enum" "const" "test" "prop" "trait" "impl" "type" "service" "shareable" "extern" "default" "layer" "bundle" "linear" "dyn" "requires" "ensures" "needs" "fails" "where" "let" "mut" "move" "view" "is" "in" "from" "catch" "provide" "defer" "errdefer" "fn" "if" "else" "match" "loop" "while" "for" "continue" "return" "break" "try" "assert" "fail" "scope" "fork" "all" "race" "race_ok" "with_timeout"] @keyword
(type_path) @type
(type_parameter name: (identifier) @type)
(scalar_type) @type.builtin
((type_path) @type.builtin (#any-of? @type.builtin "str" "Vec" "Option" "Result" "Map" "Set" "Box" "Copy" "Eq" "Shared" "Mutex" "Atomic"))
(member_expr property: (identifier) @prop)
; What follows a dot is a field, a module, a type or a case. A capital tells the last two from the rest.
((member_expr property: (identifier) @const) (#match? @const "^[A-Z]"))
((member_expr object: (member_expr property: (identifier) @type)) (#match? @type "^[A-Z]"))
((member_expr object: (primary (path (path_segment (identifier) @type)))) (#match? @type "^[A-Z]([A-Za-z0-9]*[a-z][A-Za-z0-9]*)?$"))
(field_initializer name: (identifier) @prop)
(call_expr function: (primary (path (path_segment (identifier) @func))))
(call_expr function: (member_expr property: (identifier) @func))
(generic_call_expr function: (member_expr property: (identifier) @func))
(construct_expr (path (path_segment (identifier) @type)))
(construct_expr (member_expr property: (identifier) @type))
(implicit_variant) @const
(manifest_item ["Package" "Workspace"] @type.builtin)
(attribute) @attribute
(fn_item name: (_) @decl.func)
(struct_item name: (_) @decl.struct)
(enum_item name: (_) @decl.enum)
(trait_item name: (_) @decl.protocol)
(type_item name: (_) @decl.type)
(const_item name: (_) @decl.const)
(service_item name: (_) @decl.protocol)
(layer_item name: (_) @decl.class)
(bundle_item name: (_) @decl.type)
(field name: (_) @decl.prop)
(variant name: (_) @decl.case)
