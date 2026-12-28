(comment) @comment
(string) @string
[(integer) (float)] @number
["and" "break" "continue" "def" "elif" "else" "for" "if" "in" "lambda" "not" "or" "pass" "return"] @keyword
[(true) (false) (none)] @keyword
(escape_sequence) @character
((identifier) @const (#match? @const "^_?[A-Z][A-Z0-9_]+$"))
(attribute attribute: (identifier) @prop)
(dictionary (pair key: (string) @prop))
((call function: (identifier) @_l arguments: (argument_list . (string) @url)) (#eq? @_l "load"))
((call function: (identifier) @_l arguments: (argument_list (string) (string) @func.builtin)) (#eq? @_l "load"))
(call function: (identifier) @func)
(call function: (attribute attribute: (identifier) @func))
((call function: (identifier) @func.builtin) (#any-of? @func.builtin "load" "glob" "select" "package" "exports_files" "rule" "attr" "provider" "aspect" "depset" "struct" "module" "bazel_dep" "use_extension" "use_repo" "register_toolchains" "len" "range" "enumerate" "zip" "fail" "print" "dict" "list" "str" "sorted" "archive_override" "git_override" "workspace"))
((identifier) @type.builtin (#any-of? @type.builtin "attr" "ctx" "native" "DefaultInfo" "OutputGroupInfo" "RunEnvironmentInfo" "PyInfo" "CcInfo" "JavaInfo"))
((identifier) @type (#match? @type "^[A-Z][A-Za-z0-9]*Info$"))
((identifier) @type.builtin (#any-of? @type.builtin "DefaultInfo" "OutputGroupInfo" "RunEnvironmentInfo" "PyInfo" "CcInfo" "JavaInfo"))
(parameters (identifier) @prop)
(keyword_argument name: (identifier) @prop)
((string) @url (#match? @url "^\"(@[A-Za-z0-9_.-]*)?//"))
((string) @url (#match? @url "^\":[A-Za-z0-9_./-]+\"$"))
(expression_statement (string) @doc)
(function_definition name: (identifier) @decl.func)
(module (expression_statement (assignment left: (identifier) @decl.const)))
(call arguments: (argument_list (keyword_argument name: (identifier) @_n value: (string (string_content) @decl.target))) (#eq? @_n "name"))
