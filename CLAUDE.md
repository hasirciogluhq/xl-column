# xl-column

Immutable column files for the xlang programming language.

## Commits

- Never add `Co-Authored-By` trailers or any AI attribution to commits, pull requests, tags or release notes unless explicitly asked.
- Write short [Conventional Commits](https://www.conventionalcommits.org/) (`feat: ...`, `fix: ...`) that say what changed.
- release-please makes the releases from them; never edit `CHANGELOG.md` or `.release-please-manifest.json`, or push a version tag, by hand.

## Layout

- `src/writer.xl` and `src/segment.xl` are the two sides a user sees. `src/block.xl` codes the values of one column in one group,
  `src/footer.xl` the end of the file; `ints`, `texts`, `bits` and `wire` are the parts of both.
- No module opens a file or a connection: bytes come through `Source`.
- `docs/format.md` describes the bytes. A change of them needs a new number (encoding, compression or version) and a change there;
  what a released version wrote must stay readable.
- Bytes from a segment never reach a `panic`, an `unwrap` or an unchecked index: `Cursor` gives them, and a wrong one is an error.
- Tests that use helpers under `#if test` stand under it too, or programs that import the package do not compile.

## Development

```sh
xl test                       # inline tests and test/*.test.xl
xl test --test src/block.xl   # the inline tests of one file
test/run.sh                   # what CI runs
```
