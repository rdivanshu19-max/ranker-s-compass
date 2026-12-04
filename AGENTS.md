# Architecture Rules

- Keep app MCP on the SDK-generated single endpoint; derive caller-dependent tools from verified identity, and re-check authorization inside every privileged handler so catalog visibility is never the security boundary.
- Keep Reality Lab as one app route with separate owner-scoped persistence for trap attempts, backlog items, and chapter recall, because these are distinct student records with the same private ownership rules.