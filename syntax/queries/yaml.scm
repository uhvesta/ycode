(comment) @comment
[(single_quote_scalar) (double_quote_scalar) (block_scalar)] @string
[(integer_scalar) (float_scalar)] @number
[(boolean_scalar) (null_scalar)] @keyword
(block_mapping_pair key: (_) @prop)
[(anchor) (alias) (tag)] @attribute
(stream (document (block_node (block_mapping (block_mapping_pair key: (_) @decl.prop)))))
["---" "..."] @keyword
