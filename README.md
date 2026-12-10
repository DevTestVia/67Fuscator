# 67Fuscator

Lua 5.1 VM obfuscator with register-based bytecode, control-flow flattening, polymorphic CFF state machine, encrypted payload, and binary-search-tree dispatch.

## Structure

- `src/lexer.lua` — Lua 5.1 tokenizer (escapes, long strings, numbers)
- `src/parser.lua` — full Lua 5.1 AST parser
- `src/ast_optimizer.lua` — constant folding, dead-branch removal
- `src/compiler.lua` — AST → register-based bytecode
- `src/bytecode_optimizer.lua` — jump threading, NOP elimination, dead code removal
- `src/serializer.lua` — bytecode → binary payload
- `src/minifier.lua` — token-based minifier
- `src/vmgen.lua` — VM generator (CFF, binary tree dispatch, encrypted payload)
- `src/engine.lua` — orchestrator
- `cli.lua` — CLI entry
- `bot.py` — Discord bot

## Usage

### CLI

```bash
lua5.1 cli.lua input.lua output.lua obfuscate
lua5.1 cli.lua input.lua output.lua minify
