(comment) @comment
[(string) (raw_string) (heredoc_body)] @string
(number) @number
["case" "do" "done" "elif" "else" "esac" "export" "fi" "for" "function" "if" "in" "local" "then" "while" "readonly" "unset" "until" "select"] @keyword
(command_name) @func
((command_name) @func.builtin (#any-of? @func.builtin "cd" "echo" "exit" "set" "test" "printf" "source" "trap" "return" "read" "shift" "eval" "exec"))
(variable_name) @const
(simple_expansion) @const
(function_definition name: (word) @decl.func)
((command name: (command_name) @_f argument: [(string) (raw_string)] @holes.percent) (#eq? @_f "printf"))
