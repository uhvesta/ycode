[(line_comment) (block_comment)] @comment
((line_comment) @doc (#match? @doc "^//[/!]"))
[(string_literal) (raw_string_literal)] @string
(char_literal) @character
[(integer_literal) (float_literal)] @number
["as" "async" "await" "break" "const" "continue" "dyn" "else" "enum" "extern" "fn" "for" "if" "impl" "in" "let" "loop" "match" "mod" "move" "pub" "ref" "return" "static" "struct" "trait" "type" "union" "unsafe" "use" "where" "while" "yield"] @keyword
[(mutable_specifier) (super) (crate) (self) (boolean_literal)] @keyword
(lifetime) @keyword
(type_identifier) @type
(primitive_type) @type.builtin
((type_identifier) @type.builtin (#any-of? @type.builtin "Self" "String" "Vec" "Option" "Result" "Box" "Arc" "Rc" "HashMap" "HashSet" "Duration" "Instant" "PathBuf" "Path" "Iterator" "Default" "Clone" "Copy" "Debug" "Send" "Sync" "Mutex" "RwLock" "From" "Into"))
((scoped_identifier path: (identifier) @type) (#match? @type "^[A-Z]"))
((scoped_identifier name: (identifier) @type) (#match? @type "^[A-Z]"))
((scoped_type_identifier path: (identifier) @plain))
(field_identifier) @prop
(shorthand_field_identifier) @prop
(call_expression function: (identifier) @func)
(call_expression function: (field_expression field: (field_identifier) @func))
(call_expression function: (scoped_identifier name: (identifier) @func))
((call_expression function: [(identifier) (scoped_identifier name: (identifier))] @type) (#match? @type "^[A-Z][A-Za-z]*$"))
((identifier) @type.builtin (#any-of? @type.builtin "Some" "None" "Ok" "Err"))
(macro_invocation macro: (identifier) @macro)
"!" @plain
(attribute_item) @attribute
(inner_attribute_item) @attribute
(attribute_item (attribute arguments: (token_tree (identifier) @type)))
(function_item name: (identifier) @decl.func)
(declaration_list (function_item name: (identifier) @decl.method))
(function_signature_item name: (identifier) @decl.method)
(struct_item name: (type_identifier) @decl.struct)
(enum_item name: (type_identifier) @decl.enum)
(trait_item name: (type_identifier) @decl.protocol)
(type_item name: (type_identifier) @decl.type)
(impl_item type: (type_identifier) @decl.ext)
(enum_variant name: (identifier) @decl.case)
(field_declaration name: (field_identifier) @decl.prop)
(const_item name: (identifier) @decl.const)
(static_item name: (identifier) @decl.const)
(mod_item name: (identifier) @decl.type)
