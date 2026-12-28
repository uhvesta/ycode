[(line_comment) (block_comment)] @comment
((line_comment) @doc (#match? @doc "^//[/!]"))
[(string_literal) (raw_string_literal)] @string
(char_literal) @character
[(integer_literal) (float_literal)] @number
["as" "async" "await" "break" "const" "continue" "dyn" "else" "enum" "extern" "fn" "for" "if" "impl" "in" "let" "loop" "match" "mod" "move" "pub" "ref" "return" "static" "struct" "trait" "type" "union" "unsafe" "use" "where" "while" "yield"] @keyword
[(mutable_specifier) (super) (crate) (self) (boolean_literal)] @keyword
; What borrows is tan.
(lifetime) @attribute
(reference_type "&" @attribute)
(reference_type (mutable_specifier) @attribute)
(reference_expression "&" @attribute)
(reference_expression (mutable_specifier) @attribute)
(self_parameter "&" @attribute)
(self_parameter (mutable_specifier) @attribute)
(self) @quiet
; Where a function can leave or wait is orange.
["return" "await" "unsafe"] @macro
(try_expression "?" @macro)
(escape_sequence) @character
((identifier) @const (#match? @const "^[A-Z][A-Z0-9_]+$"))
(use_declaration argument: (identifier) @type.builtin)
(use_declaration argument: (scoped_identifier path: (_) @type.builtin))
(use_as_clause path: (scoped_identifier path: (_) @type.builtin))
(use_wildcard (_) @type.builtin)
(scoped_use_list path: (_) @type.builtin)
((use_list (identifier) @type) (#match? @type "^[A-Z]"))
(type_identifier) @type
(primitive_type) @type.builtin
((type_identifier) @type.builtin (#any-of? @type.builtin "Self" "String" "Vec" "Option" "Result" "Box" "Arc" "Rc" "HashMap" "HashSet" "Duration" "Instant" "PathBuf" "Path" "Iterator" "Default" "Clone" "Copy" "Debug" "Send" "Sync" "Mutex" "RwLock" "From" "Into"))
((scoped_identifier path: (identifier) @type) (#match? @type "^[A-Z]"))
((scoped_identifier name: (identifier) @type) (#match? @type "^[A-Z]"))
; The modules on the way to a name, as where they are brought in.
((scoped_type_identifier path: (identifier) @type.builtin) (#match? @type.builtin "^[a-z_]"))
((scoped_type_identifier path: (scoped_identifier name: (identifier) @type.builtin)) (#match? @type.builtin "^[a-z_]"))
((scoped_identifier path: (identifier) @type.builtin) (#match? @type.builtin "^[a-z_]"))
((scoped_identifier path: (scoped_identifier name: (identifier) @type.builtin)) (#match? @type.builtin "^[a-z_]"))
; A case of an enum, after the enum.
((scoped_identifier path: [(identifier) (scoped_identifier)] @_p name: (identifier) @prop) (#match? @_p "(^|::)[A-Z][A-Za-z0-9]*$") (#match? @prop "^[A-Z]"))
(field_identifier) @prop
(shorthand_field_identifier) @prop
(call_expression function: (identifier) @func)
(call_expression function: (field_expression field: (field_identifier) @func))
(call_expression function: (scoped_identifier name: (identifier) @func))
((call_expression function: (identifier) @type) (#match? @type "^[A-Z][A-Za-z]*$"))
((call_expression function: (scoped_identifier path: (_) @_p name: (identifier) @prop)) (#match? @_p "(^|::)[A-Z][A-Za-z0-9]*$") (#match? @prop "^[A-Z]"))
; What a macro is given is only a row of names and signs.
((token_tree (identifier) @type) (#match? @type "^[A-Z][A-Za-z0-9]*[a-z]"))
(token_tree "." . (identifier) @prop)
(token_tree (identifier) @func . (token_tree . "("))
((token_tree (identifier) @type.builtin . "::") (#match? @type.builtin "^[a-z_]"))
((token_tree (identifier) @_p . "::" . (identifier) @prop) (#match? @_p "^[A-Z]") (#match? @prop "^[A-Z]"))
(token_tree (identifier) @macro . "!" @macro . (token_tree))
((identifier) @type.builtin (#any-of? @type.builtin "Some" "None" "Ok" "Err"))
(macro_invocation macro: (identifier) @macro "!" @macro)
(attribute_item) @attribute
(inner_attribute_item) @attribute
(attribute_item (attribute arguments: (token_tree (identifier) @attribute)))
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
; The places that a message fills in.
((macro_invocation macro: (identifier) @_m (token_tree (string_literal) @holes.braces)) (#match? @_m "^(e?print(ln)?|format(_args)?|write(ln)?|panic|(debug_)?assert(_eq|_ne)?|todo|unreachable|unimplemented|trace|debug|info|warn|error|bail|ensure|anyhow)$"))
((macro_invocation macro: (scoped_identifier name: (identifier) @_m) (token_tree (string_literal) @holes.braces)) (#match? @_m "^(e?print(ln)?|format(_args)?|write(ln)?|panic|(debug_)?assert(_eq|_ne)?|todo|unreachable|unimplemented|trace|debug|info|warn|error|bail|ensure|anyhow)$"))
((token_tree (identifier) @_m . "!" . (token_tree (string_literal) @holes.braces)) (#match? @_m "^(e?print(ln)?|format(_args)?|write(ln)?|panic|(debug_)?assert(_eq|_ne)?|todo|unreachable|unimplemented|trace|debug|info|warn|error|bail|ensure|anyhow)$"))
; The same for a case with fields, which reads as a type to the grammar. `Self::Item` elsewhere is one.
((struct_pattern type: (scoped_type_identifier path: (_) @_p name: (type_identifier) @prop)) (#match? @_p "(^|::)[A-Z][A-Za-z0-9]*$"))
((struct_expression name: (scoped_type_identifier path: (_) @_p name: (type_identifier) @prop)) (#match? @_p "(^|::)[A-Z][A-Za-z0-9]*$"))
((scoped_type_identifier path: (identifier) @type) (#match? @type "^[A-Z]"))
((scoped_type_identifier path: (identifier) @type.builtin) (#eq? @type.builtin "Self"))
