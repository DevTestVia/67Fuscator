# 67Fuscator

lua obfuscator with custom bytecode VM, control-flow flattening, and encrypted payload.

## Structure

- `src/helpers.lua` — base36, bit_xor, identifier generation
- `src/lexer.lua` — Luau tokenizer
- `src/parser.lua` — bytecode compiler + instruction fusion
- `src/isa.lua` — dynamic opcode allocation
- `src/serializer.lua` — armored constant/instruction serializer
- `src/cff.lua` — control-flow flattening state machine generator
- `src/vmgen.lua` — VM engine + dispatch (binary tree / multi-bucket)
- `src/minifier.lua` — token-based minifier
- `src/engine.lua` — orchestrator
- `cli.lua` — CLI entry point
- `bot.py` — Discord bot

## Usage

### CLI
```bash
lua5.1 cli.lua input.lua output.lua obfuscate
lua5.1 cli.lua input.lua output.lua minify
