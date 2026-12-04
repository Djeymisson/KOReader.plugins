# Development tools

Tools for working on the plugins in this repository. Nothing here is part of a
plugin: the release zips contain only the `.koplugin/` folders, so none of it is
shipped or installed on a device.

| Folder | What it is |
|---|---|
| [`dictionaryexplorer/`](./dictionaryexplorer/README.md) | Tests, performance budgets and benchmarks for the Dictionary Explorer plugin, run inside a real KOReader without a window |
| [`lookuppreview/`](./lookuppreview/README.md) | Tests for the Lookup Preview plugin, run inside a real KOReader without a window |
| [`deploy.sh`](./deploy.sh) | Sends one plugin to a KOReader device over SSH (`tools/deploy.sh IP [plugin]`), with only the files it needs |
| [`pageanchor/`](./pageanchor/README.md) | Behaviour simulation for the Page Anchor plugin, run with plain Lua and stand-ins for KOReader (no install needed) |
