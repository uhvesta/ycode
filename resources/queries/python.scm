(comment) @comment
(string) @string
(interpolation) @plain
[(integer) (float)] @number
["and" "as" "assert" "async" "await" "break" "class" "continue" "def" "del" "elif" "else" "except" "finally" "for" "from" "global" "if" "import" "in" "is" "lambda" "nonlocal" "not" "or" "pass" "raise" "return" "try" "while" "with" "yield" "match" "case"] @keyword
[(true) (false) (none)] @keyword
((identifier) @keyword (#any-of? @keyword "self" "cls"))
(attribute attribute: (identifier) @prop)
((identifier) @type (#match? @type "^[A-Z][A-Za-z0-9]*[a-z]"))
(type (identifier) @type)
((identifier) @type.builtin (#any-of? @type.builtin "int" "str" "float" "bool" "bytes" "list" "dict" "set" "tuple" "object" "type" "Exception" "ValueError" "KeyError" "TypeError" "RuntimeError" "TimeoutError" "Path" "Iterator" "Iterable" "Callable" "Any" "Optional" "Sequence" "Mapping"))
(call function: (identifier) @func)
(call function: (attribute attribute: (identifier) @func))
((call function: (identifier) @type) (#match? @type "^[A-Z]"))
((call function: (identifier) @func.builtin) (#any-of? @func.builtin "print" "len" "range" "open" "enumerate" "zip" "map" "filter" "sorted" "sum" "min" "max" "any" "all" "isinstance" "getattr" "setattr" "hasattr" "super" "iter" "next" "repr" "round" "abs"))
(keyword_argument name: (identifier) @plain)
(decorator) @attribute
(decorator (call function: (identifier) @attribute))
(expression_statement (string) @doc)
(function_definition name: (identifier) @decl.func)
(class_definition body: (block (function_definition name: (identifier) @decl.method)))
(class_definition body: (block (decorated_definition (function_definition name: (identifier) @decl.method))))
(class_definition name: (identifier) @decl.class)
(class_definition body: (block (expression_statement (assignment left: (identifier) @decl.prop))))
(module (expression_statement (assignment left: (identifier) @decl.const)))
