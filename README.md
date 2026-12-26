# xl-column

Column files for [xlang](https://github.com/hasirciogluhq/xlang): rows go in, one compact immutable segment comes out, and a query
reads only the columns and groups of rows it needs, from a disk or from S3.

It is made for logs, traces and other records that are written once and filtered often.

## Install

```bash
xl pkg add github.com/hasirciogluhq/xl-column
xl pkg install
```

## Writing

```xlang
from "github.com/hasirciogluhq/xl-column" import SegmentWriter, ColumnType

local w = SegmentWriter()
local time = w.column(&String("time"), ColumnType.Int)
local level = w.column(&String("level"), ColumnType.Text)
local trace = w.idColumn(&String("trace_id"))           // with a bloom filter
w.setInt(time, 1766700000000000000)
w.setText(level, &String("error"))                      // no trace_id: it is null in this row
w.endRow()
local bytes = w.finish()                                // write it with xl-disk or xl-s3
```

- **Columns** may appear at any row; the rows before are null there. A name can have one column for each type, so a field that is a
  number today and a text tomorrow loses nothing.
- **Order.** Rows keep their order. Sort them by time: the times then take about a byte each, and a time range needs few groups.
- **Groups** end after `groupRows` rows (8192) or `groupBytes` bytes of values (8 MiB). `level` (6) is that of DEFLATE; 0 turns it off.
- **Memory.** The writer holds the finished blocks until `finish`. `size()` says how large the segment is so far.

## Reading

```xlang
from "github.com/hasirciogluhq/xl-column" import Memory, openSegment

local source = Memory(&bytes)
local segment = openSegment(source, bytes.length() as u64)?
local time = segment.find(&String("time"), ColumnType.Int).unwrap()
local level = segment.find(&String("level"), ColumnType.Text).unwrap()
for group in 0..segment.groupCount() {
    if !segment.mayMatch(time, group, &low, &high) { continue }     // Option<Value>; None leaves a side open
    local blocks = segment.readBlocks(source, level, group, 1)?
    for row in 0..segment.groupRows(group) { println("{}", blocks.get(0).textAt(row)) }
}
```

[examples/logs.xl](examples/logs.xl) is a whole program. Every read gives a `Result` with a `ColumnError`; `describe(&e)` is its text.

| Method of `Segment` | |
|---|---|
| `rows()`, `groupCount()`, `groupRows(group)`, `columnCount()` | |
| `find(&name, type)`, `name(column)`, `kind(column)` | columns are numbers from 0 on |
| `mayMatch(column, group, &low, &high)` | false when no row of the group can have a value there |
| `range(column, group)`, `nulls(column, group)` | what the footer knows about a block |
| `readBlocks(source, column, first, count)` | decodes neighbouring groups with one read |
| `readBlooms(source, column)` | the bloom filters, with one read; `mayContain(group, &text)` asks them |

| Method of `Block` | |
|---|---|
| `isNull(row)`, `value(row)` | `value` is an `Option<Value>` of any type |
| `intAt`, `floatAt`, `boolAt`, `textAt`, `ints()` | without a copy; the type must be that of the column |
| `entryCount()`, `entry(i)`, `entryOf(row)` | the distinct texts of a block: test each once instead of every row |

- **Footer.** `openSegment` needs one read, or two for a segment with many columns. A `Segment` holds no data, so keep it for later
  queries; threads may share it.
- **Damage.** Every block, the filters and the footer have a checksum. A damaged block fails alone; the others stay readable.
- **Merging.** `writer.copy(column, block, row)` takes a value over from another segment.

## Sources

A `Source` reads a range of bytes. For a file of [xl-disk](https://github.com/hasirciogluhq/xl-disk):

```xlang
class DiskSource {
    file: *File
    fn init(self, file: *File) { self.file = file }
}
impl Source for DiskSource {
    fn read(self, offset: u64, n: usize, out: *String) -> Result<bool, String> {
        switch self.file.readExactAt(offset, n, out) {
            case Result.Ok(got) { return Result.Ok(true) }
            case Result.Err(e) { return Result.Err(describeDisk(&e)) }      // `describe` of xl-disk
        }
    }
}
```

For [xl-s3](https://github.com/hasirciogluhq/xl-s3) the method calls `bucket.getRange(&key, offset, n)` and appends the part to `out`.
An interface value borrows, so keep the source in a variable.

## Size and speed

200,000 synthetic log lines with seven columns, about 45 MB as JSON, on one core of a cloud machine with `-O2`: written in 1.5 s, 6.8 MB
large, more than half of it random trace ids. Reading all levels takes 2 ms, all messages 59 ms.

## Not built

- Nested values, lists, decimals. Put them into a Text column as JSON.
- Zstandard; the format has room for it.
- Filters and aggregates: the caller loops over the blocks.
- Segments larger than memory.

## Development

```bash
xl test        # inline tests, then test/*.test.xl
test/run.sh    # what CI runs, with the example
```

[docs/format.md](docs/format.md) describes the bytes. Releases are made by
[release-please](https://github.com/googleapis/release-please) from [Conventional Commits](https://www.conventionalcommits.org/) on
`main`.

## License

Apache 2.0
