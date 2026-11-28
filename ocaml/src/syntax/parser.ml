let document ?(kind = Schema.Pipeline) source = Schema.validate kind (Entries.parse source)

let parse source = Pipeline_lower.lower (document source)
