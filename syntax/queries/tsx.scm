;+ typescript
; Markup: an element of the page is a keyword, and one made here is a type.
(jsx_opening_element name: (identifier) @keyword)
(jsx_closing_element name: (identifier) @keyword)
(jsx_self_closing_element name: (identifier) @keyword)
((jsx_opening_element name: (identifier) @type) (#match? @type "^[A-Z]"))
((jsx_closing_element name: (identifier) @type) (#match? @type "^[A-Z]"))
((jsx_self_closing_element name: (identifier) @type) (#match? @type "^[A-Z]"))
(jsx_attribute (property_identifier) @attribute)
(jsx_expression ["{" "}"] @character)
