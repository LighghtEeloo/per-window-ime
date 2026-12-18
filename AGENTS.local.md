# Per Window IME

This is an independent Swift package and macOS application.
Follow [AGENTS.md](AGENTS.md). Write documentation in Chinese and code identifiers in English.

- [README.md](README.md) owns setup, verification commands and operating limits.
- [DESIGN.md](DESIGN.md) owns the product goals, scope and observable behavior.
- Keep application text in the English and Simplified Chinese Localizable.strings tables.
- Keep window and input source state in memory.
  Do not read text content or log window identities.
- Run `make check` before committing.
  Build products belong in the system temporary directory.
- Keep local task records and previews in `archive/tasks/<year>/`, outside version control.
