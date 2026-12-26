# Segment format, version 1

A segment holds rows with named, typed columns. It is written once and never changed. Rows are cut into groups; the values of one
column in one group are a block.

```text
segment := head  blocks  filters  footer  tail
head    := "XLCS"  version:u32
tail    := footer size:u32  CRC-32C of the footer:u32  version:u32  "XLCS"
```

The blocks of the first column come first, in the order of their groups, then those of the second column, and so on, so that a column
is one range of the file. The bloom filters follow in the same order. A reader starts with the last 16 bytes.

All fixed numbers are little-endian. The other notations:

| | |
|---|---|
| `number` | 1 to 10 bytes with seven bits each, the lowest first; the high bit says that more follow |
| `signed` | a `number`: 0, -1, 1, -2 are 0, 1, 2, 3 |
| `text` | `number` of bytes, then the bytes |
| `packed(n, w)` | `n` values of `w` bits (0 to 64), the first in the lowest bits, filled up to a byte, then 8 zero bytes |
| `small(n)` | `n` numbers below 2^32: the least one as `number`, `w:u8`, `packed(n, w)` of the distances from it |

## Footer

```text
footer := number of groups  { rows of the group:number }
          number of columns { column }
column := name:text  type:u8  offset of its first block:number
          hasBloom:u8  [ offset of its first filter:number  CRC-32C of its filters:u32 ]
          { block }                                     one for each group
block  := nulls:number                                  nothing more follows when all rows are null
          stored size:number  raw size:number  encoding:u8  compression:u8  CRC-32C of the stored bytes:u32
          hasRange:u8  [ low  high ]
          [ size of the filter:number ]                 when the column has bloom filters
```

- A group has 1 to 1,048,576 rows.
- Types: 0 Int (`i64`), 1 Float (`f64`), 2 Bool, 3 Text (any bytes). Two columns may share a name when their types differ.
- `low` and `high` are a `signed`, 8 bytes of a float, one byte or a `text`. They bound every value of the block except NaN. Texts are
  cut to 32 bytes; a cut `high` is raised, so that it stays above the values. Without a possible bound `hasRange` is 0.

## Block

The stored bytes are the raw bytes, or with compression 1 their DEFLATE stream (RFC 1951). Other numbers are free for later versions.

```text
raw := [ packed(rows, 1), 1 for a row with a value ]    when some rows are null
       the values of the other rows
```

With `n` values:

| Encoding | Bytes |
|---|---|
| 1 IntOffsets | `base:signed unit:number w:u8 packed(n, w)`; a value is `base + unit * x` |
| 2 IntDeltas | `first:signed base:signed unit:number w:u8 packed(n - 1, w)`; a value is the one before plus `base + unit * x` |
| 3 FloatPlanes | the lowest bytes of all values, then the second ones, up to the eighth |
| 4 BoolBits | `packed(n, 1)` |
| 5 TextPlain | the sizes as `small(n)`, then the texts |
| 6 TextDictionary | number of entries `d:number`, their sizes as `small(d)`, the entries, then the entry of each value as `small(n)` |

Arithmetic of 1 and 2 wraps at 64 bits. `unit` is the greatest common divisor of the distances.

## Bloom filter

`d` distinct texts of a block get `ceil(10 d / 8)` bytes. With `h` the XXH64 of the text (seed 0) and `m` the number of bits, the
seven bits of a text are `((h mod 2^32) + i * ((h >> 32) | 1)) mod m` for `i` from 0 to 6. Bit `b` is bit `b mod 8` of byte `b / 8`.
A block without values has no filter.
