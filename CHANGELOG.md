# Changelog

## 2.9.2 (unreleased)

Two things that were slow because they ran in the interpreter when they did not have to.

- **`f'v` runs as one vector op when `f` is elementwise**: a monadic lambda whose body only ever extends
  elementwise -- arithmetic and comparison on its parameter and scalar constants -- is applied once to the whole
  vector instead of once per boxed item. `+/{x*x+1}'v` over 10M ints: **319 ms -> 12 ms (26x)**. The lambda is
  proved elementwise by scanning its bytecode (`aeok`, src/b.c) against a whitelist of opcodes that extend
  elementwise; a call, branch, global, index or list fails the scan and the per-item loop runs as before, and the
  result's shape is checked before it is trusted, so `{5}'v`, `{|x}` or `{x+1 2}` keep their old answers.
  Two things make the fused answer *byte*-identical to the loop's, not merely numerically equal, which a first cut
  of this got wrong: the loop collects items into the width its own answer for one item has, so `{x+1}'1 2 300` is
  32-bit where the plain vector op stays 16-bit -- the same numbers, but `` `ser `` records the width. The operand
  is therefore widened to that type when the vector op does not land on it by itself (it usually does: `x*x`
  overflows a short anyway, so the common case is still one pass). And INTEGER results only: `x-0n` on a list sets
  the NaN sign bit where item-by-item does not, so a float result is left to the loop. Both are pinned by
  `tests/test_core.k` (`amendAllNumbersSyntax`, `amendAllLessNaN`).
- **`mmu` on two dense float matrices is a C kernel**: four rows and eight columns at a time, so the running sums
  stay in registers across the k loop. 600x600: **65 ms -> 22 ms (2.9x)**; `spectralnorm` 111 -> 83 ms. Everything
  else -- vectors, int or ragged rows -- still runs the k version (`mmuK` in std.k), which is unchanged.

On-disk data:

- **A table splayed into a partition enumerated its symbols against the wrong sym file** (data loss). `splay` took
  the table's directory's parent as the database, so `splay["db/2026.01.03/trades";t]` wrote `db/2026.01.03/sym`
  while `loaddb`, `ptab` and `upsert` all resolve against `db/sym`. The column then read back as whatever the root
  sym held at those indexes -- different symbols, no error. `splay`, `dload`, `dcols` and `get` now all use
  `hdb.dbof`, which `upsert` already used: the parent, unless it looks like a partition, in which case one above.
  `Q.dpft` passed the database in explicitly and was never affected.
- **`dcols[dir;cs]` reads named columns only**. A splayed table's columns are separate files, so the ones left out
  cost nothing: a flat column is mmapped and a symbol column is the only one that is resolved against the sym file.
  Opening a three-column 5M-row table warm costs 7.7 ms; one float column of it costs 3.8 ms. The 2.8 ms that
  separates them is the symbol column's resolve (0.56 ms per million rows) and the 0.96 ms is mapping the third
  column, so what `dcols` saves is exactly the columns it skips. On a wider table it saves proportionally more.
- **A symbol column resolves on several threads**: the index-to-symbol pass is split over `AMBER_THREADS` workers.
  5M rows 7.9 -> 6.8 ms; the pass is allocation-bound rather than bandwidth-bound, so this is modest.

REPL:

- **`\v` `\f` `\d` work again in repl.k**: the lookup that sends `\a`-style commands to their help never missed, so
  every one-letter command got swallowed. `\v` also goes into the scroll-back now, it used to vanish on scrolling.
- **`\d` is usable**: inside a namespace a name it doesn't have is read from the root, the way q's `.q` words are
  seen everywhere, so `sum`, qSQL and your own root globals just work there. Assignments still stay in the namespace.

CSV:

- **`.csv.read` and `.csv.infer`**, as in KDB-X's csv module: no type string, every column gets typed from its text.
  Bools (true/yes/t/0/1), longs, floats, dates (`-` `.` `/`, or m/d/y and d/m/y with `dateOrder`), ISO
  timestamps (`T`, a blank or `D`, a `Z` on the end), minutes, seconds, times, timespans, chars, then symbol or
  string by how many distinct values there are. Options go in a dict: `.csv.read[f;([frugal:1b])]`, plus
  `delimiter` (or from `.tsv`/`.psv`), `header`, `types`, `columns`, `nrows`, `sample`, `symMaxGranularity`,
  `discardEmpty`, `nulls`, `dateOrder`; an unknown key is an error. Unlike a sampled guess it looks at every row, so
  a value the sample missed never turns into a null. Runs on csvr's parallel parser, csvr itself is unchanged
  (same answers, same speed). Checked against a separate Python model on ~23,700 random files, every option,
  delimiter and quoting style, some under ASan, some big enough to split over threads: no differences.
- **What came with it**: `"D"$` takes `2026-01-02`, `2026/01/02` and `20260102`, `"P"$` takes ISO with a `T` or a
  blank and a `Z`, and both go item by item over a list of strings. `'[f;enlist]` takes 1 to 8 arguments, as q.
  `.ns.name` works for any namespace, not just `.Q .j .z .h`. `([a:1;b:2])` is a dict.

## 2.9.1

Fixes from running real q code, and appends that don't copy anymore.

- **qSQL a lot quicker**: on 1M rows, `distinct select ...` 2 s -> 9 ms, `where` with a few constraints runs the
  later ones on the rows the first kept (8.5 -> 2.5 ms), `lj`/`ij` 2-3x (a 1M-key `lj` 55 -> 15 ms), and a group-by
  with several aggregates hashes its key once and does them all in one pass (8 by sym: 59 -> 15 ms). Under it: `in` and `?` on a few
  symbols compare a block at a time, finds that miss a lot use 4-key buckets with no branch, dense keys a direct
  table, and gathers with misses no branch either.
- **Quicker on the Mac (arm64)**: float `|/` `&/` `mmin` `mmax`, float `<` `>` and bucket finds use NEON, ~1.8x.
- **`?` on floats hashes**: a float list with more than 16 items scanned itself for every probe. 10M lookups into 1000
  floats went from 0.6-0.9 s to 23-93 ms.
- **Moving windows quicker**: `msum` `mavg` skip the null tests when nothing is null, and `mmax`/`mmin` run several
  van Herk blocks at once, so their compare chains overlap. 5-12% on `msum`/`mavg`, `mmax[1000]` 1.5x.
- **`?` with misses is quick again**: since 2.9.0 a miss is the count, which took two more passes over the result
  after the find. The find writes the count itself now, 10% quicker than 2.9.0 on 100k and 1M lookups, as quick as
  before the change.
- **Who may connect**: `\p 5000` listens on this machine only now, `\p 0.0.0.0:5000` (or `-p host:5000`) opens it
  wider. `.z.pw` and q's `-u`/`-U` password files decide who gets in, a no being `'access` as in q, and a port open to
  the network with none of them says so. Before, anyone who could reach the port could run code here.
- **Appending to a table on disk**: `` `:db/t/ upsert t `` adds the rows to the end of the column files, Amber's or
  q's, as q does, so an append costs the new rows. A crash halfway leaves the table as it was.
- **Databases survive a crash**: a table goes to disk whole or not at all, kill -9 or power cut included. Files are
  synced before they're renamed in, a new or rewritten table is built under a hidden name and renamed in, and two
  writers adding symbols take turns on the sym file. `AMBER_FSYNC=0` skips the syncs. Also fixed: `\l` of a
  database skipped a splayed table sitting next to the partitions.
- **The `\` menu, redone**: six new pages (on disk, IPC, charts, speed, errors, every REPL command and key) and the
  rest brought up to date, in columns that line up, readable on a light terminal and with a screen reader. Every
  example on them is run by the tests, so none can go stale.
- **Appends in place**: `v,:x` and `` `t insert `` add to the end of the list or table when nothing else holds it, as
  q's do. They copied the whole thing every time, so a loop of them got slower as it grew: 20,000 inserts into a
  10-column tickerplant table went from 18 s to 23 ms, and `v,:1` in a loop is 110x quicker.
- **peach starts in microseconds**: every worker queued on one lock to wake up and again to finish, so a peach cost
  ~0.3 ms before any work. The work goes out with no lock now and sleeping workers wake each other, so 10 small items
  take 5 us, not 300 (kdb+ 80, l 4).
- **peach gives memory back**: what the workers made and the main thread let go of stayed with the main thread, so the
  workers mapped new memory every call (20 calls making 200 MB each grew to 3.1 GB). It goes back to them now: 0.9 GB,
  and 3x quicker.
- **Threads fit the cores you give it**: pinned with taskset or a benchmark runner's `--cores`, Amber still started a
  thread per CPU on the machine, so 14 threads fought over 4 cores. It counts the cores it may use now (`AMBER_THREADS`
  still wins): a 4-core fft run went from 180 to 160 ms and 814 to 580 MB.
- **Loops and calls 3-6x quicker**: small ints skip the verbs' type checks, longs past 2^31 change in place when one
  variable holds them, `do`, a test and its branch, and a call to a function in a local are one step each, and a call
  no longer clears and copies its frame with `memset`. Per step: a `do` loop 86 -> 19 ns, `while` 74 -> 21, `$[..]` 97 ->
  25, calling a lambda 125 -> 19, `each` with a lambda 93 -> 48. That's l's speed or better, and 3-7x kdb+'s.
  `\disasm` shows loops right again.
- **Fixed**: on a top-level line, a name set after a `do` was a local of that line, gone on the next one
  (`t0:.z.p; do[n;..]; t1:.z.p` left no `t1`).
- **Fixed**: a query's `where` or `by` on a line of its own after the `from` line, a `where` going on past a comma,
  and a comment between a query's lines. They were run as statements of their own (`'a`).
- **Fixed**: `value` of text with a query in it, as in `value "select from t where a>2"` (it was `'a`).
- **kdb+ string columns**: `\l db` reads q's nested columns too (a string per row, or a list), so a table with a
  string column loads. It was `'nyi`.
- **Quicker finds, grouped sums and `x[]+:1`**: `x?y` and `in` pick a way by the probes' shape, so ten keys into a
  dict of a million are 30x quicker, two dicts of string keys join 30x quicker and `?x` is 7x. `select .. by` is up to
  2x from 512 rows, and `x[]+:1` on a list of numbers is one add over the list (300x on 10k items).

## 2.9.0

- **q's other temporals**: minutes `09:30`, seconds `09:30:15`, months `2026.03m`, timespans
  `0D01:00:00.000000000` and typed nulls `0Nd 0Nt 0Np 0Nn 0Nu 0Nv 0Nm`, with q's arithmetic (a timestamp minus
  one is a span, a date plus a span a timestamp), compares across kinds, casts, `"N"$` `"U"$` `"V"$` `"M"$`,
  `xbar`, `type` and json. A run of 234 temporal q lines went from 13% the same as q to 99%, and the
  everyday ones from 97% to 97.4. `date+1` over a list of dates got 12x quicker, the rest is as fast.
- **Typed temporal lists**: a list of dates (or times, minutes, ...) is its own type now, like q's vectors, held as
  its numbers. Sort, distinct and compares on them got 10-25x quicker, `` `date$ `` of timestamps 250x, and they
  print and read back as q's (`2026.01.01 0N`, `2026.01 2026.02m`, `` `date$() ``). Column files keep them flat.
- **More of q's semantics**: find of a missing item is the count (`1 2 3?4` is `3`, it was `0N`), int nulls stay null
  in arithmetic (`0N+1` is `0N`, `+/` skips them as `sum`), `-3!x` is q's show text, and an undefined name's error
  is the name. The two everyday q batteries went from 97.3% the same as q to 98.8% and 98.5%, the temporal one to 100%.
- **Talks to q**: q's wire format both ways. `hopen`, `h x`, `neg[h] x`, `\p`, `.z.pg` `.z.ps` `.z.po` `.z.pc` `.z.w`,
  the timer (`\t`, `.z.ts`), logs and `-11!` replay, q's logs too. A whole kdb+ tickerplant runs on Amber as is.
- **Scripts read like q's**: a list, a lambda or a `select` split over indented lines is one statement, and a
  `.q` script loads the q libraries first. `read0` `read1` `system` are in, and a missing item of a list of
  lists is its empty list (`(1 2;3 4) 5` is `` `long$() ``, it was `0N 0N`).
- **kdb+'s own databases**: `\l db` reads one q wrote (its column files, enums and sym file, even with no `.d`), and
  `.Q.dpft` or `set` into it writes q's files back, so q still reads it after. `count`, `cols` and `tables` see a
  partitioned table as q does, `key` of a directory lists it, and `\l dir` goes into it, so `\l .` reloads.
- **A serving q process's console**: a script with a port or a timer open reads its console a line at a time, as q's,
  so rlwrap works and what the handlers print doesn't stair-step. Tables show cut to the screen, a timer's or a
  handler's error is one line (`'2026.10.13T14:20:00.000 type`), and a trap doesn't print the report first anymore.
- **Bits of q a real plant needed**: `.z.P .z.N .z.D .z.T .z.Z` are local time, `.Q.w[]` real memory, `{ [x] ..}` with
  a blank before the args, `@[h;msg;f]` and `.[h;args;f]` on a handle, `select`/`update`/`delete from `t` by name,
  `xasc`/`xdesc` of a keyed table, `@[`v;i;f;y]` on a global, and `3#select ..`.
- **Fixed, found running real q code**: a process that defines its own `upd` (every tickerplant does) made `update`
  call it, and `.z.D` in a query inside a lambda was taken for a local `z`, so the lambda came back a projection. `dstr` and
  `d2ymd` take a date as well as its day number, so `dstr z.d[]` works again.
- **Changed, to match q**: `09:30:00` is a second (a time keeps its ms, `09:30:00.000`), `date+0N` is `0Nd`
  (was 'domain), `"D"$"x"` is `0Nd` (was 'parse), a time minus a time is a time, json writes `2026-03-15`, and `-8!`/`-9!` are q's bytes
  (Amber's own are `` `ser ``/`` `des `` now).

## 2.8.0

q code runs like q now. A run of about 2,000 everyday q lines against q itself went from 80% the same to 97%,
and nothing got slower.

- **Build**: `-fwrapv`, like ngn/k, so int maths that overflows wraps as k says (`0N*0N` is 0) instead of
  being undefined behaviour in C. No speed lost (58 benchmarks, about 1% faster overall).
- **Quicker q code**: a query run again skips its parse (`select` on a 4-row table 20 µs to 3, `select by`
  76 to 7), `asc`/`<` of symbols sorts only the distinct names (200 ms to 4 on 1M rows of 8 symbols), and
  `sum` `avg` `max` `min` `count` `first each` over lots of short lists take the primitive's own each
  (`sum each` 20 ms to 3 on 100k lists). `each` is a verb now, so any `f each x` costs a bit less.
- **More like q**: `if` `do` `while`, `<>` `>=` `<=`, `'` to signal and `@[f;x;h]` to trap, q's casts
  (`` `long$ `` `"J"$` `` `date$ `` `` `year$ ``...), `upsert`, `` `t insert ``, `n!t`, `xcol`, `cut`, `bin`, `avgs`,
  `inv`, `md5`, `.Q.n` with its dot, and qSQL in a lambda sees its args and locals. Fixed quiet wrong answers:
  `x<>y`, `"hello" ss "l"`, `1 2 3^0N 5 0N`, `7 mod -3`, `0!kt`, `mmu` of vectors, q-style `wj`. Not slower.
- **And a second round**: `f [x;y]` with a blank before the bracket, `.z.s`, `'[f;g]`, `` `7 `` symbols, `til -1` is
  'domain, `x div 0` 0N in a list too, `5 mod 2.5` as q, two general lists fill item by item, `select[n]` in a lambda,
  a comparison's column is `x`, `.Q.fmt` right-aligns, `.Q.id` of a symbol. Int `div` by a list got 20% quicker.
- **Changed**: `type` gives q's numbers (`@x` the letter), `wj`/`wj1` take `(q;aggs..)`, two lists the same
  length fill with `^` (else it's still except), and a trap's handler gets just the message (`"type"`).
  An int list against a number past its width gives a byte mask, so an empty `where` is 50x quicker.
- **Lots of edges as q**: about 270 fixes merged since 2.7.2, mostly amends (`@` `.` and `x[i]:` on dicts, tables
  and keyed tables, new keys and columns, failed amends that keep the variable), joins, dict arithmetic, grade
  and find of dicts and tables, temporal parts of lists and tables, `sublist`, `var` and the moving sums, json,
  and peach's errors. Amends are quick again and short string lookups too.
- **Browser**: the notepad's engine builds again, with `tan` and friends and floats printed as here.

## 2.7.2

qSQL uses the threads now, and group-by on symbols got a lot quicker on one thread too.

- **On threads**: maths, compares, casts, `null` and `where` on big vectors, and group-bys keyed on
  symbols. On 10M rows with 14 threads `select sum sz by sym` went 38 ms to 10, `avg px by sym` 47 to 9,
  `max px, min px by sym` 50 to 13, `distinct sym` 6.5 to 2.
- **One thread**: `select sum sz by sym` 72 ms to 17, `max px, min px by sym` 104 to 35, `dev px by sym`
  116 to 79 (`dev`/`var` by group are fused now), `distinct sym` 19 to 8.
- **Fixed**: in 2.7.1 a by-query with no where-clause took the slow path.

## 2.7.1

qSQL gets a lot faster: a 96-command benchmark had the slow spots, and they're gone.

- **Way faster**: `select distinct` (7.5 s to 20 ms on 10M rows), `like` on symbols (2.7 s to 86 ms),
  `update ... by` (5.4 s to ~0.3 s), `select by k`, `count i by k`, functional `?[...]`/`![...]`,
  `deltas`/`ratios` (they turned floats into a general list), `0^x` on floats, `group` of symbols (4x),
  `within` in one pass, and a select with no where-clause no longer builds a mask the size of the table.
- **Fixed**: `update ... by ... where ...` ignored the where-clause.

## 2.7.0

Tables on disk, and attributes that behave like q's.

- **On disk**: binary column files that map into memory (`src/dsk.c`), `` `:db/t/ set t `` / `get`, a
  sym file per database, `Q.en`, `Q.dpft`, and `\l db` (or `loaddb`) for partitioned databases.
  `select`/`exec` prune partitions, map only the columns they use, and group by the partition column
  per partition. A 10M-row table loads in ~6 ms. `dset`/`splay`/`partsave` write the new format and
  still read the old text files.
- **Attributes**: `` `s#x `u#x `p#x `g#x `#x `` and `attr`, the way kdb+ 4.1 does them on lists,
  tables, dicts and keyed tables, sorted dicts look up by steps, and what keeps an attribute matches q.
  Checked against q.exe: 508 fixed cases and 12,000 random ones. An unparted `` `p# `` is still
  `'p-fail` (q says `'u-fail`).
- `` `:path `` symbols are file handles, as in q.
- Fixes on the way: `` x in () `` and `` ()?`a `` were `'rank`; copying an empty general list could free
  junk (`'UNMAP`); nested qSQL (`` exec a from update ... from t ``) now works; `update` with no
  where-clause keeps the new column's attribute.

## 2.6.0

Threads and fusion come in from the experimental branch. Big vectors now use all the cores, and
small ones don't notice.

- **Threads inside primitives**: sort, grade, `xasc`, find, `in`, the `aj` match, gather, distinct
  of ints, group aggregates and float sum/dot/max/min split over `AMBER_THREADS` once a vector is
  big. On 14 threads: find 4.6x, `in` 3.4x, distinct 3.3x, float sums 2.9x, table sort 1.9x.
- **Fusion**: inside a lambda, `+ - * % & |` trees over float or int vectors (comparisons at the
  top, `+/` on top) run in one cache-sized pass instead of a vector per verb. Same bits as before.
- **The pool stays up** between calls, so a small call right after a big one costs nothing extra.
- **`abs`** is one pass instead of five.
- **One thing to know**: float sums of 1M+ items add in fixed 64K blocks, so the last digits can
  differ from 2.5.0, but they're the same at any thread count. `AMBER_THREADS=1` turns threads off.
- The VM's start is pinned to 64 bytes, which ends the 5-8% nbody swing between builds.

## 2.5.0

A long bug list worked through (crashes first, then wrong answers), and a pile of places where Amber
now answers like q. Nothing got slower, and a few things got a lot faster.

- **Crashes and leaks**: closing stdin/stdout/stderr with `>`, deep recursion inside `peach`, except
  on a bit list, an empty table's amend, a racy lambda cache in `peach`, and `aim`/`plot` reading a
  range as two addresses. All gone.
- **Wrong answers**: `x!y` of huge floats, find of `()` in floats, `-1_` on a general list, bit-list
  literals, roll past 2^29, arrow int32 nulls, `pj` with char or nested columns, `xasc` on a mixed
  column, `=(1;"ab")`.
- **Dicts**: `+ - * % & |` and `,'` with keys on one side work as in q (empty dicts, repeated keys
  too), and equal keys skip the lookup, ~400x faster on 1M keys.
- **Dates and times**: only the documented arithmetic (date+2.3 used to give nonsense, now it's
  `'type`), and `2026.01.01 2026.01.02` is a list.
- **q names**: `sums prds prd wsum wavg svar sdev cov cor` skip nulls, `cov` keeps its digits far
  from 0, `prev next all differ vs rotate distinct raze` do what q does, `wsum` and `med` give floats,
  `xgroup` is keyed, `xasc`/`xkey` refuse a missing column, JSON writes number keys as strings.
- **qSQL**: where-clauses cascade, columns get q's names (`v v1`, `x`), an atom column is stretched,
  and `exec -1+n` no longer negates everything (`{[x]-1+x}` was `-(1+x)`).
- **wj** counts the quote in force at the window start, as q's does; `wj1` is the old one.
- **Fix round from pull requests**: float parsing rounds right, amend by key ~40% faster, dates and
  timestamps grade ~90% faster, `ej` 12-68% faster, three crash fixes; `aj`/`wj` take `!n` as a time
  column.
- **Faster on the way**: `cor` 3x, `prev`/`next` on floats ~100x, `differ` 7-17x.

## 2.4.2

- **table cells**: `t[i;c]:y` amends that one column instead of rebuilding the table, so 10,000
  single-cell amends went from ~113 s to ~2 ms; a nested assignment at many keys is linear too.
- **dates, times and timestamps** sort by value (timestamps used to sort by where they sat in
  memory), and `aj`, `aj0` and `wj` take them as time columns.
- **`ej`** gives every matching row, as q's does.
- **parsing**: a number right before `-` with a float later on is no longer read as a float, and a
  long strand of float literals parses about twice as fast.
- **JSON** `` `j? `` and `` `j@ `` are safe inside `peach`.
- **crashes and leaks**: seven small fixes, among them trapped `'stack`/`'rank` errors slowly using up
  the call depth, and two C API key-list leaks. Int scans, seeded folds and amends at indices no
  longer rely on signed overflow.
- No speed was lost: every hot path these touch was timed against 2.4.1.

## 2.4.1

- **nesting has a limit.** More than 512 levels of brackets, lambdas, chained verbs or adverbs is
  `'limit` now, it used to run the C stack out and crash.
- **piped input**: a line of 256 bytes or more no longer kills the process, and a line that
  arrives in two reads runs whole.
- **faster**: reverse is one copy (bytes 8 at a time, ~8x quicker on a byte vector), `0 :':x` is one
  pass instead of two, and so is `m!x` for a power of two on a shared vector. The bignum collatz
  loop at 2^18 went from ~300 to ~255 ms.
- **benchmarks**: every current table in `docs/BENCHMARKS.md` re-measured on 2.4.1, and
  `bench/run_suite.sh` (the suite behind §2) is in the repo again.

## 2.4.0

Tail calls, and a big round of fixes that came in as pull requests: nulls the q way for the q-named
aggregates, floats compared and ordered by value, unsigned chars, and a long list of crashes and
limits gone. The core suite is 460 cases now.

- **tail calls.** A call whose result is the function's result reuses the frame, so tail recursion
  has no depth limit: `{$[x;o x-1;0]}1000000` is fine, mutual recursion too. It used to stop at
  2048 with `'stack`. Code written for other k's runs as is, e.g. the recursive collatz entry.
- **nulls, q style, for the q names.** `sum avg min max mins maxs` skip nulls as q's do (`sum 0N 1`
  is `1`); `+/ &/ |/` stay k. The int null converts to `0n`, dict arithmetic fills only missing
  keys, `pj` fills with 0. No nulls, no extra pass: they cost what they did.
- **floats by value.** `-0.0` and `0.0` are one value and so is every NaN, for `=`, find,
  distinct, group, sorting, and the times in `aj`/`wj` (compared as floats now, not truncated).
- **chars are unsigned among themselves**: sorting, `< >`, and `& |` of two chars give a char.
- **q compatibility**: `div` and `xbar` as q, JSON (true/false, nulls, surrogate pairs, two
  buffer overruns), `asof`, `lj`, casts, float literals with more digits than fit, date and time
  literals check their fields, `?` of a table gives its distinct rows.
- **limits**: 65536 globals then a trappable `'limit` (it ended the process), 1024 mapped
  regions, a 2048-byte bytecode buffer, literals of any length, impossible sizes are `'limit`, and
  a failed `a[i]:v` keeps `a`.
- **crashes and memory errors**: symbol printing, the lexer, `` `s$ ``, `ajs`, peach `'noupdate`,
  `-8!`/`-9!`, dict keys, bit-boolean take/drop/cut, keyed tables in arithmetic, and a generic
  list on the left of `/` no longer loops forever.
- **faster**: masked float sums, `+/x@&x>50` on 10M floats 49 ms to 10 ms, `+/((x*2.5)+y)@&x>50`
  56 to 26 ms, and they equal the unfused expression bit for bit now. Float find is ~2x faster too.

## 2.3.1

Crashes, a few quiet wrong answers, and amends that went quadratic. Every fix has its own cases in a
new core suite (`tests/test_core.k`, 78 of them, runs with the rest).

- eight crash and memory fixes ported from ngn/k: a long `$[..]` branch jumped one byte short,
  dotted names past 8 parts, dropping from bit booleans, `` `hex?`` on bytes over 127, join and
  n-ary scan counts of 2^32 and up, long non-ASCII names, scans reading 64 bytes past their
  arguments, and `n!2.5` freeing a big `n` it still used, plus two leaks (a million of them
  peaked at 269 MB, 38 MB now).
- a projection called with one argument too many wrote past its 8 slots. `'rank` now. And an
  8-ary projection with two gaps, both filled, works (it said `'rank`).
- `f@&m` handed back `f` instead of applying it.
- in a function over 255 bytes of bytecode a local's last use wrapped around, so the function
  quietly gave wrong answers. More than 255 stack slots is `'limit`.
- adding a key to a dict whose keys or values are a range (`!n`) looped forever.
- amending many indices with a change of type, or a dict at many keys, was quadratic: 50k
  indices took 1.9 s, about 1 ms now. It squeezes once at the end too, so `x[0 1]:(d;e)` with
  same-keyed dicts gives a table, same as `(d;e)` does.

## 2.3.0

Mostly a bug hunt. Ran a property/differential sweep over the fast paths and it turned up more
wrong answers than I'd like, plus a few crashes. All fixed, each with a regression test. Then a
round of kernel work.

### Wrong answers (all silent in 2.2.0)

- `<x` on 8-byte data (int64, floats) whose values fit within 2^32 of each other picked the
  4-byte radix kernel for 8-byte keys: a valid permutation, just not sorted. `=x` sits on that
  grade, so groups came out duplicated. Any CSV int64 column with both signs was enough.
- a sorted vector kept `` `s`` after an in-place write, so `s[0]:9000` then `s?9000` said `0N`.
  Every in-place write drops the attribute now.
- find also binary-searched `` `p`` vectors, which aren't sorted. And `` `sa`` `` `pa`` `` `ua``
  never looked at the data; now they check it (`'s-fail` `'p-fail` `'u-fail`, like q). `gentq`
  and `genopt` were marking within-sym-sorted columns `` `s``, stopped that.
- the compiler folded `-0.0` and `0.0` literals into one constant, so `{1%(0.0;-0.0;x)}[1.0]`
  gave `-0w -0w 1.0`.
- `=` and `?` on floats holding both zero spellings (or two NaN spellings) depended on order
  and length. Now `-0.0` is `0.0` and each group keeps its first spelling, same as find.
- `avg` on int64 wrapped. Sums as floats now, like q.
- `|\`, `|/` and `|':` started from `-0w`/`-0W`, which isn't below NaN/`0N` in Amber's order,
  so `|\0n 1.0` began with `-0w`. They start from the first element now.
- grouped min/max of an all-NaN group gave `0w`/`-0w` instead of `0n`, and grouped min
  (`gmin`, `` `gagg``) skipped NaNs that `&/` returns. Both use `&/`'s order now, NaN lowest.
- `|':`/`&':` with a seed at the top of the storage width (`127|':` on bytes, `0N&':`)
  answered seed, seed, seed... which is right for a scan, not for each-prior.

### Faster

A/B against 2.2.0, same machine, same run, native builds, 10M rows (the scout matrix). Nothing
got slower beyond run-to-run noise.

- `?x` (distinct) on ints: 1.9×, and 3.9× when there are ~100k distinct values.
- sorting a float column that holds whole numbers skips a pass: 2.6× if it's already sorted,
  1.1× if not.
- `mmax`/`mmin` are van Herk/Gil-Werman now, the same cost whatever the window: 2.3× at 64.
- `msum`/`mavg` run blocked running sums: 1.5× at a window of 16, 1.35× at 256.
- find on int64 keys: 1.4×. Inner join 1.2×.
- `_x%y` on ints is one exact integer pass (that's the benchmarks game's collatz, 1.3×), and
  `(1_x) OP ((-1)_x)` reads `x` once.

### Crashes

- `|':` on int64 wrote its seed into the vector's header (refcount) and fell over later
  (inherited from ngn/k).
- `x?y` with int64 keys spanning the whole range built a zero-slot table and wrote past it.
- `x@&y` segfaulted when `&y` failed (negative counts, a float mask).
- `-9!` double-freed on truncated input and called through an unchecked verb index.
- `peach` workers assigning a global raced on it. That's `'noupdate` now, like q.
- `peach` over anything that parses (`. "1+",$x`, ``. `k x``) had the workers parsing over
  each other: bogus `'parse`, then a segfault. Parse and compile take a lock inside `peach`
  now; the work itself still runs in parallel.

### Other fixes

- the symbol table isn't capped at 64 KB any more (`'SYMS`), and interning is a hash, not a
  linear `strcmp` scan over everything interned so far.
- `peach` runs in parallel under 1025 items (the morsel was a fixed 1024), maps a dict's values
  like `'` does, and re-raises the worker's own error.
- `csvr` on a missing file raises `'io` instead of returning `::`.
- native and portable builds give the same floats (`-ffp-contract=off`).
- builds on Cygwin and passes every K suite there (there's a CI job for it now): file reads
  fall back to `pread` where the mmap trick isn't allowed, and `env` comes from `environ`
  (walking past argv crashed `peach`). No `libamber.so` on Cygwin.
- builds with GCC 14, which turned a pointer-type mismatch in `wsm` into an error.

## 2.2.0

A correctness and performance release. Five defects that returned a **wrong value rather
than an error** are fixed; the charts learned to label a temporal axis as a time; the query
layer stopped materialising tables it never reads and gained q's sorted/limited `select[…]`;
and two more fusions land, one of which removes a random gather from every non-integral sort.

Every performance change was verified by running `tests/test_fusion_diff.k` and
`tests/test_arith_diff.k` under a build of the previous commit and under the new one and
diffing: **1,085,384 and 32,185 lines, byte-identical**.

### Fixed: wrong answers

- **A name that is also an infix verb was always read as the verb.** The parser decided
  infix-ness from the name alone, so a lambda *parameter* called `ss` (or `in`, `except`,
  `xasc`, … , 21 names in all) was parsed as the verb: `{[r;ss] 1_ss}` built a *projection* instead
  of dropping and silently returned its input. The same applied to a global the program had
  rebound to data (`ss:5` then `1_ss`). A parameter of the lambda being parsed, and a name
  currently bound to something that is not a rank-2 function, are no longer read as verbs. A
  name that is not bound at all still follows the keyword list, which is what keeps the
  library's own source parsing while it is being loaded.
- **`in` and the set operations were wrong for an atom right argument.** An atom fell through
  the C membership kernel onto `~^y?x`, and with an integer atom `y?x` is k's **random deal**,
  not find. `1 2 3 in 2` answered `1 1`, two random picks, the wrong values *and* the wrong
  length, with no error; `` `a`b`c in `b `` raised `'domain`; `1 2 3 except 2` was empty where
  q gives `1 3`. `except`, `inter` and `union` are all defined on `in` and were all affected.
- **`?` (distinct) was not a function of its input.** `-0.0` and `0.0` were two values for
  `?` and for find, but one value for `=`, `~`, `in` and `=` (group). Worse, *which* answer
  you got depended on the vector's **length**: `o.c`'s generic distinct reaches find for a
  short vector and `~':` (match, which calls them equal) for a long one, so

  ```
  #?(-0.0 0.0)          / 2        <- two elements
  #?(300#-0.0 0.0)      / 1        <- the same two values, six hundred times
  ```

  Both now answer 1. `-0.0` and `0.0` are one value for distinct and find, which agrees
  with the rest of Amber, with q (`count distinct (0.0;-0.0;1.0;0.0)` is 2 there too), and
  with itself at every length. Distinct keeps the **first** spelling it saw, as q does.
  This reverses half of a 2.0.1 note: `-0.0` no longer "stays distinct in `?`". The other
  half stands: the **collation** is unchanged and `-0.0` still sorts before `0.0`, which is
  now a tie-break between equal values rather than a strict ordering.

  Find on floats went through `fLL`, a raw 64-bit word compare; floats now use `fFL`, which
  normalises the one double that has two spellings (a compare and a cmov per element). NaN
  still compares by bit pattern, which is q's answer too, so `(0n;1.0)?0n` is 0, not a miss.

  `unqrangeF` no longer declines a column containing `-0.0`: its integer key collapses the
  two spellings, which used to be the reason to refuse and is now the correct behaviour. So
  a price column with a signed zero in it keeps the fast distinct path instead of falling to
  the K-level sort-and-dedupe.

  Verified: both differential oracles byte-identical (1,085,384 and 32,185 lines), so no
  sort, grade or fusion path moved; 14 new cases in `tests/test_sort_window.k` pin the
  answer at each length that changes which path is taken.
- **`fby` on several group columns answered per column, not per row.** q lets the group
  spec be a list of columns, as in `(max;px) fby (sym;ex)`, but `=` on a list of columns
  groups *the columns*, so a 5-row table grouped on two columns returned **two** values
  instead of five, with no error. The table spelling (`([]s:sym;e:ex)`) was always right,
  because a table's count is already its row count. The list form is now flipped to rows
  first, and only when the shape says so: `#g` is the column count and `#*g` the row
  count, so an ordinary group vector, and a general list that really has one item per
  datum, are both left exactly as they were.

  Separately, `fby` **inside a where-clause** turns out to have worked all along:
  `select from t where px=(max;px) fby sym`. `docs/MISSING.md` listed it as missing. It is
  now tested (7 cases) so the claim cannot drift again, and the doc is corrected.
- **Float literals below `1e-308` did not parse.** `pfu` clamped an out-of-range exponent and
  returned *before* advancing the parse cursor, so `1e-309` left `e-309` in the input and the
  literal died with `'value` (and `1e309` likewise). Every subnormal double was unwritable,
  a round-trip hole, since `std.k`'s text `ser`/`deser` is `` `k `` followed by `eval`. A
  subnormal now parses to its actual value rather than to 0, and `1e309` reads as `0w`.
- **`?x` on a float column allocated `2n` hash slots up front**, 320 MB for a 10M-element
  column holding a handful of distinct values. It now grows with the distinct count, as the
  integer path already did.
- **`vlen` counted bytes, not display columns**, so every non-ASCII character in a table cell
  made that row's border too long (a box-drawing glyph is three bytes). It now counts UTF-8
  code points.

### Charts

- **Temporal axes.** An axis whose values are a time is labelled as a time instead of as the
  integer the column holds. `xunit`/`yunit` take `` `num `` `` `time `` (ms of day) `` `sec ``
  `` `date `` (days since 2000.01.01) `` `stamp `` (ns since 2000.01.01), or `` `auto ``;
  `tplot`/`dplot`/`pplot` are `xyplot` with the unit supplied. Ticks land on round clock and
  calendar boundaries, and the tick *count* is derived from how wide that unit's labels are,
  so a 19-character timestamp label no longer loses most of its ticks to collision. The plot
  area is unaffected, because labels live in the gutter.
- **`candle` carries its bar times**, so OHLC bars from `bars[10;t]` are labelled with clock
  times instead of being an unlabelled row of boxes; its price gutter formats to a sensible
  number of decimals instead of truncating an exact double to eight characters.

### qSQL

- **`select[n]`, `select[>col]`, `select[<col]`, `select[n;>col]`**: q's sorted and limited
  select, with q's clause order (where → by/select → sort → limit), negative limits taking
  from the end, several keys applying right-to-left so the first listed is primary, and
  support on keyed (by-clause) results. Accepted by the bare prompt form and by `sel"…"`.
- **The filtered table is only built where it is read.** `sel` computed `qwhere[u;m]` before
  it knew which branch would run, so `select from t` rebuilt every column of every row to
  answer a query that asked for the table, and a fused `by` query built a table the fused path
  never looks at. At 2M rows: `select from t` **8.2x**, an 8-column table **19.0x**, `by`
  queries **1.8–2.9x**.

### Performance

- **`` `csvr `` is 40x faster and uses a fifth of the memory.** On a 693 MB, 16.5M-row file
  it now loads in 0.30 s instead of 12.2 s, with a 0.94 GB peak instead of 5.2 GB. The file is
  mapped and split into one chunk per thread, and each chunk parses straight into the final
  columns. Numbers take an exact fast path and fall back to `strtod`. The output is
  bit-identical to the old reader, which `csv.c` keeps as a reference; `` `csv0 `` checks the
  two against each other and `` `csvx "path" `` does the same for any file. This also fixes a
  heap overflow in the old reader on files with lone-CR line endings.
- **`+/(a ± s*b)@&m` is one pass.** Each piece was already fused, but chained they still wrote
  and re-read an 80 MB intermediate at 10M elements. **1.46x**; the expression now runs at
  memory bandwidth.
- **A keys-only radix sort.** `asc` on a column the counting kernel declines, which is every
  non-integral column, meaning every real price series, used to grade and then gather, and the
  gather is a fully random 80 MB read (132 ms of a 320 ms sort at 10M). The order-preserving
  key the radix already sorts is a *bijection*, so the sort now permutes the keys and maps
  them back: no index vector, 8 bytes per element per pass instead of 12, and no gather.
  **2.29x** on non-integral floats, **1.43x** on a wide span. A *grade* still uses the
  index-carrying radix, because equal keys are indistinguishable once the gather is gone, which is
  exactly why a permutation cannot be recovered.
- **The float range scan is split in two and no longer calls `floor()`.** It sat on the hot
  path of every float sort, grade, distinct and multi-column tablesort and ran at 3.4 GB/s,
  five times off memory bandwidth. Float sort **1.73x**, already-sorted **2.92x**, float grade
  **1.42x**, float distinct **2.13x**.

### Benchmarks

The comparative matrix grew a **scan** operation (`scan_f`, the materialised running sum),
a family it had no representative of, and a different shape from a reduction: `+\` writes *n*
elements where `+/` writes one, so it is store-bandwidth bound, and an engine that parallelises it
has to choose an association. Implemented in all seven engines plus the C reference; the answer is
read back from three positions so an implementation correct only at its endpoints cannot pass, and
every partial sum is an exact integer below 2^53 so the answer is association-independent.

Re-run on the final tree: **24 operations × 13 engines**, 10M elements, median of 5 timed runs
after 2 warm-ups, every engine on one thread, every timing gated on an exact answer match against
the C reference: zero `WRONG`, zero `BADDATA`, zero `ERROR`.

* Faster than the **C reference on 16 of 24** (`member` 9.7x, `sort_presorted` 7.0x,
  `distinct_100k` 6.0x, `sum_i` 5.4x, `grade_i` 3.7x).
* Faster than **CBQN on 12 of the 20** operations both implement, up from 11 of 19.
* The **fastest of the twelve published engines on 9**: `sum_i`, `grade_i`, `member`,
  `distinct_100k`, all four `group_*`, and `asof`.

CBQN's four large wins (`sum_f`, `max_f`, `sort_f`, `sort_presorted`) are a *storage-width*
difference, not a kernel one: BQN has no int/float distinction, so a vector of values 0..999 is
stored narrow and CBQN reads 10–20 MB where Amber reads 80. Measured directly, `simd_sum_f64`
moves 80 MB at 18.5 GB/s and `simd_max_f64` at 15.7 GB/s, which is this machine's single-core bandwidth.

**Publication hygiene.** `bench/scout/strip_private.py` is new: it removes the engines whose
figures may not be published (one engine is run under an evaluation licence whose terms forbid
disclosing benchmark information) from a results file, and `--check` exits non-zero if one appears
anywhere in it, whether in the matrix, scaling buckets, engine map or machine block. That removal used to be a
manual step. `bench/scout/report.py` is scored against the C reference throughout, instead of
generating a section headed with that named comparison. `scout.py --build` now builds **and runs**
(it used to build and exit, which looked like the harness had died); `--build-only` keeps the old
behaviour.

### Tests

1434 K assertions, up from 1309, including a new `tests/test_chart.k` (63) and new sections in
`tests/test_infix.k`, `tests/test_qsql.k`, `tests/test_sort_window.k`, `tests/test_fusion_diff.k`
and `test.k` for every defect above. The whole suite is also green under AddressSanitizer +
UndefinedBehaviorSanitizer, including the sanitized fuzz pass and the `libamber.so` C API leg,
with zero sanitizer diagnostics.

## 2.1.0

A performance release. Every change keeps the language's results bit-identical (the two
differential scripts in `tests/` compare 1.1 million lines of output between the 2.0.1 and
2.1.0 binaries) except two deliberate fixes noted below. Measured on the 23-operation
comparative matrix (`bench/scout`, 10M elements, one core), the portable build is now faster
than CBQN on 11 of the 19 operations both implement, up from 4; group-by is 5-7x faster,
membership 5x, high-cardinality distinct 9x, the as-of join 5x, moving windows 2.5x, `+/x*y`
2x, and every kernel that lives in `src/simd.c` runs its AVX2 body inside the **portable**
binary.

### Engine

- **Function multiversioning.** `src/simd.c` is compiled with
  `__attribute__((target_clones("avx2","default")))` on x86-64 ELF builds without `-march`,
  so the default `./build.sh` binary selects AVX2 kernels at load time on a CPU that has them
  and still runs on any x86-64. `` `simd[] `` reports the backend as `vec256-mv` (AVX2
  selected) or `vec128-mv` on such builds. The `AMBER_NATIVE=1` build is unchanged.
- **Idiom fusion in the compiler.** `+/x*y`, `+/x=y`, `+/x<y`, `+/x>y`, `+/x@&m`, `x@&m`,
  `a+s*b` and `a-s*b` (with `s` a numeric literal), `x@<x` and `x@>x` compile to one fused
  primitive each instead of a chain that materialises intermediates (`\disasm` shows the
  fused call). Every fused entry point falls back to the very primitives it replaces for any
  operand shape it does not handle, so results are identical, including NaN, `-0.0`, nulls,
  generic lists and masks with counts above 1.
- **Fused group aggregate.** `` `gagg (op;k;v[;m]) `` does `acc[group] op= v` in one pass
  (`op` in `` `sum`count`min`max`avg`first`last ``; keys in first-appearance order, exactly as
  `=k`; optional 0/1 mask `m` skips rows). Library verbs `gsum gavg gmin gmax gcount gfirst
  glast` wrap it and keep the portable K definition as their fallback.
- **qSQL fast path.** A `select agg col, ... by ... from t [where ...]` whose every item is a
  simple aggregate over a real column is answered through `` `gagg `` with the where-clause as a
  mask -- no filtered table, no per-group sub-tables, no lambda per group. Same result table,
  same key order, same column types. Anything else takes the generic path unchanged.
- **Membership.** `` `memb (x;y) `` answers `x in y` in one pass (a bitmap over the set's
  range when it fits 8 MB, else a hash sized to the set); `in` uses it, with `~^y?x` as the
  fallback. `?` (find) on symbol vectors takes the hash/LUT index path (it was a linear scan).
- **Sorting.** A value sort (`asc`, `x@<x`, `` `srt``) of an integral-valued float vector is a
  counting sort with no grade and no gather; an already-sorted input is answered with itself;
  results carry the `` `s `` attribute. Multi-column `xasc`/`xdesc` packs the columns' key
  bytes into one 64-bit key and runs a single radix when they fit; float columns holding
  integral values are keyed by integer value; symbol columns are ranked through a direct
  table.
- **Distinct** at high cardinality uses a bitmap over the key range (up to 2^26 keys) and a
  hash that grows with the distinct count beyond that (the table used to be sized to the
  input length).
- **As-of join.** The per-trade group-slice pass (`` `wjb ``) uses a direct table for a
  single narrow key column; the join now runs at the speed of one binary search per row.
- **Moving windows** no longer copy float inputs, take their scratch from the bucket
  allocator instead of a fresh mapping per call, and `mmin`/`mmax` keep a ring.
- **Arithmetic.** Subtraction is a direct kernel (it was `x + -y`, a full extra pass);
  integer add/sub detect overflow inside the same pass (was a second pass) and write in place
  over a dying temporary; integer multiply is vectorisable; a general modulus no longer calls a
  function per element; float `|/` and `&/` run at vector width; `where` on a 0/1 byte mask is
  one branch-free pass.
- **Reductions no longer spawn OpenMP teams.** `+/`, `*/`, `&/`, `|/` over a million or more
  integers used to open a `parallel for`; with `OMP_NUM_THREADS` unset that was a 14-thread
  team per call and a slower answer. `OMP_NUM_THREADS` no longer affects Amber; multi-core work
  is `peach`.

### Behaviour changes

- Ascending value sorts return vectors flagged `` `s `` (`` `at asc x `` is `` `s ``), so a
  later `?`, `in`, `bin` or `aj` on them takes the O(log n) path. `desc`/`x@>x` do not.
- `-0.0` sorts strictly before `0.0` and stays distinct in `?`, as the code always documented:
  the counting grade's `signbit` test had been folded away by the build's `-fno-signed-zeros`,
  so a float vector containing `-0.0` was graded with it equal to `0.0`. The test is now on the
  bit pattern.

### Tests

`tests/test_arith_diff.k` and `tests/test_fusion_diff.k` are differential oracles: run each
under two binaries and `diff` the outputs. The full suite passes under ASan, UBSan and
LeakSanitizer.

## 2.0.1

Tacit **trains**, hooks and forks, are now first-class. A parenthesised,
semicolon-separated list whose every element is a function is applied as a
**train** instead of being indexed:

- **Hook** `(f;g)`: monadic `(f;g) y` is `y f (g y)`; dyadic `(f;g)[x;y]` is `x f (g y)`.
- **Fork** `(f;g;h)`: monadic `(f;g;h) y` is `(f y) g (h y)`; dyadic `(f;g;h)[x;y]` is `(x f y) g (x h y)`.

So `avg:(+/;%;#)` is a working mean, `(%;+/)` normalises a vector to sum 1, and
`(|/;-;&/)` is the range. Trains freely combine primitives, derived verbs
(`+/`), lambdas and projections; they can be named, stored and passed around
like any other value; and they apply **monadically by juxtaposition**
(`train x`) or **dyadically in bracket form** (`train[x;y]`). Nothing else
changes: a **space-separated** group `(f g)` is still ordinary right-to-left
composition (`f(g x)`), a list of four or more verbs still indexes, and any
list containing a non-function element still indexes.

Implementation: the apply path `_1`/`_2` (`src/a.c`) recognises a 2- or
3-element all-function general list and evaluates the train, applying each
primitive element straight through the index-aligned monad/dyad tables
(`v1`/`v2`) by its verb index so a stored verb never accidentally projects; any
other function element (lambda, projection, composition, derived verb) is
applied through `_1`/`_2`. The full test suite passes unchanged.

## 2.0.0

The 2.0.0 release. Charts became a real feature, with framed, auto-sizing braille plots carrying
multiple series and clock-time axes, alongside a faster `O(n)` group-by, a native REPL line
editor that is UTF-8- and cell-correct with multi-line continuation and an honest exec timer,
infix notation for the library dyads, bare qSQL inside loaded `.k` scripts, and a set of engine
and lexer fixes.

### The line editor now counts cells, not bytes

The line buffer holds **bytes**; a terminal lays out **cells**. Conflating the two broke
ordinary input:

- `città però` typed with its accents pushed the box's closing border two columns in
  (each accented letter is 2 bytes but 1 cell), leaving stale glyphs behind, so the row
  rendered as `…però    │││`.
- CJK and emoji pushed it the other way (1 lead byte counted, 2 cells drawn).
- **Backspace deleted one BYTE of a multi-byte character**, leaving a stray continuation
  byte that rendered as a replacement glyph and was then handed to the parser. `Delete`
  and the arrow keys had the same defect.
- Horizontal scrolling and truncation could cut a UTF-8 sequence in half.

`src/ln.c` gained a small UTF-8 layer for sequence length, codepoint, display width and
character-boundary stepping, and every layout and editing path now works in characters
and cells. The width table is **built in rather than taken from `wcwidth()`** on purpose:
`wcwidth()` answers according to `LC_CTYPE`, so the same line would lay out differently on
macOS and on a WSL box with a different locale, and a box that lands in a different column
per platform is worse than one that is uniformly approximate.

`u8_len` validates continuation bytes, so a lead byte claiming four bytes as the last byte
before the terminator can no longer read past the array. Verified under ASan+UBSan against
truncated emoji, lone continuation bytes, overlongs, surrogates and a buffer-full truncated
lead byte.

The caret window is computed **backward from the caret**, not by scanning forward from the
start of the buffer: measuring cells forward is quadratic per keystroke and made a
multi-thousand-character line hang outright. A 5,000-character line now types in ~2 s.

### Multi-line continuation

Typing a function across lines used to be impossible: `f:{` evaluated on the spot, printed a
puzzling `0#,!0`, and the following `}` was a syntax error. Multi-line definitions only
worked through paste.

A line that leaves a bracket open (`{`, `(`, `[`) is now understood as an incomplete
statement: the editor echoes the fragment, shows a `...>` continuation prompt aligned under
the main one, and keeps reading until the brackets balance. The fragments are joined and
handed over as **one** statement, which is also what goes into history, so `Ctrl-P` recalls
`f:{ x+1 }`, never a fragment.

```
amber> f:{
  ...> x+1
  ...> }
amber> f 41
42
```

There is **no key binding** for this. Shift-Enter is indistinguishable from
Enter in a terminal, since both send CR, unless the user opts into an extended keyboard protocol
(xterm `modifyOtherKeys`, kitty, a hand-made iTerm2 binding), so binding it would work for
almost nobody and would behave differently on macOS and WSL. Continuing on incomplete syntax
is what python, node, ghci and q all do, and needs no terminal support at all.

Depth comes from the **same** string- and comment-aware counter the bracketed-paste path uses
to rejoin a pasted multi-line function, and the fragments are joined the same way, so a
function typed by hand and one pasted produce identical text. A bracket inside a string
(`"a{b"`) or after a comment (`1+1 / a { comment`) therefore does not trigger it. `Ctrl-C`
abandons a continuation.

### The status bar's exec timer was reporting 10x

`sbexec` computed `.1*_0.5+10*sblast`. **k has no bare `.1` float literal**: `.1` lexes as the
verb `.` applied to `1`, which yields `1`, so the expression evaluated to `1*_0.5+10*sblast`,
exactly ten times the milliseconds. A 23 ms line read `230 ms`.

Separately, `fmt` called `upd[]` before formatting **every** value, and `upd` forked
`/usr/bin/env tput -S` to read the terminal size, on every single line. On macOS that cost
3–6 ms per line, because `fork` copies page tables for the 1 GB reserved heap (measured 3.0 ms,
rising to 5.8 ms after `gentq 200000`), and the status bar charged all of it to the user's
expression. The size now comes from `ioctl(TIOCGWINSZ)` via `` `bi 0``, the same probe
`src/ln.c` lays the bar out with, so the two can never disagree. `fmt`: **3.3 ms → 0.005 ms**.

| line | before | now | `\t` (eval only) |
|---|---:|---:|---:|
| `1+1` | 62 ms | **0.053 ms** | – |
| `gentq 10000` | 230 ms | **9.735 ms** | 8–9 ms |
| `gentq 100000` | – | **82.796 ms** | 81 ms |

Resolution is now 3 decimals, built from integer thousandths so no IEEE artefact reaches the
display (`0.1*818` is `81.80000000000001`, and `$` prints every digit), zero-padded so 9.008 ms
does not render as `9.8`.

### Terminal robustness

- **Resize / zoom.** A resize now releases the scroll region, wipes the whole screen, re-sets the
  region and repaints the transcript from the scroll-back ring. It assumes nothing about what the
  terminal did to the old contents, because terminals disagree: xterm clips the alternate screen
  at the bottom, Terminal.app and iTerm2 keep the bottom and shift content up, and they differ
  again on whether DECSTBM survives. Any repaint that erased "where the old footer was" left a
  stranded copy of the box on some terminal: the duplicated box seen when zooming on macOS. The
  transcript now survives a resize and reflows to the new width.
- **A resize that lands while the interpreter is busy** was never seen by the editor's read loop,
  so the previous footer stayed on screen next to the newly drawn one. Handled at the prompt.
- **Wide terminals.** Both padding paths ran through fixed 256/300-byte buffers and silently
  clamped past ~313 columns, leaving the input row's closing border short of the edge while the
  borders above and below still reached it. A Retina Mac at a zoomed-out font is routinely
  300–400 columns.
- **`Ctrl-L` is now byte-identical to `\clear`** (it was missing the `ESC[3J` scrollback wipe).
  macOS `Cmd-K` cannot be intercepted, because Terminal.app and iTerm2 clear the screen locally and send
  the program nothing, so rebinding `Cmd-K` to send `Ctrl-L` (iTerm2: Settings ▸ Keys ▸ Send Hex
  Code `0x0c`) is the only way to get exact `\clear` behaviour, and that now holds byte for byte.
- **The committed command echo erases to end of line.** A row repainted from the ring is not
  blank, so the tail of a longer previous line survived past the echoed command.
- **Caret stability.** Repainting the footer on every keystroke (tried, for `Cmd-K` recovery) made
  the caret visibly flick to the rows above and below the input line on every character typed. It
  is reverted; recovery happens once per prompt instead.
- `repl.k`'s `lines` now excludes the status bar's four footer rows, so `fmt` stops laying
  dictionaries and lists out taller than the visible region.
- Every allocation in the bracketed-paste path is checked. A paste is the one input whose size the
  user chooses, so allocation failure is reachable, and the old unchecked `realloc`/`malloc` would
  have dereferenced NULL.
- **Wide output scrolls sideways.** Output wider than the terminal, such as a table with many columns or a
  wide chart, used to wrap and mangle the box; it now clips at the right edge (auto-wrap off while
  the bar owns the screen) and **Shift-←/→**, or the horizontal mouse/trackpad wheel, pans the
  transcript across it, the same way PgUp/PgDn and the wheel scroll it vertically. The slice is
  ANSI- and UTF-8-aware, so colours and box borders stay intact as you pan.

### Engine

- **`az()` signed overflow (undefined behaviour).** It decided whether a 64-bit value fits in an
  `I` by computing `n-(I)n`. For `n = LLONG_MAX` (k's `0W`) the truncation is `-1`, so it computed
  `LLONG_MAX-(-1)`, which UBSan flagged on any qSQL path producing `0W`. It now round-trips the value
  instead: equivalent in range, defined out of it.

### Faster aggregation

- **`O(n)` counting group for 32-bit integer keys** (`o.c`). Grouping a column of `int` keys no
  longer hashes. It counts into a dense table indexed by the key, which is **5.1× faster** on the
  `group_100k` benchmark and speeds every `qby`/`xgroup` over an integer column.
- **The SIMD dot-product kernels are now wired into `wsum`/`wavg`.** They had been built but never
  called; hooking them up gives **1.9×** on the VWAP path.
- The `by`-clause machinery was rebuilt to compute each group column with the same expression
  engine the select-list uses, so `by time:1m xbar time` groups on a real computed column rather
  than on the literal text of the clause.

### Portability

- `.gitignore` covers `*.dylib` and `.DS_Store`, so a macOS build no longer leaves the tree dirty.

All of the above is covered by `tests/test_statusbar.py`, which now also drives resize/zoom bursts,
UTF-8 input, long-line responsiveness, `Cmd-K` recovery, caret stability (asserted on the emitted
bytes, because a rendered grid cannot see a cursor that returned before the next flush) and multi-line
continuation.

### Charting is now a feature, not a party trick

`plot` used to draw a bare braille canvas: no frame, no axis, min/max scaling straight off the
data, one series only, and every point joined to the next, which meant a series with more
points than pixel columns rendered as a solid black smear. All of that is replaced.

Everything now funnels into **`chart`**, which takes a dictionary of options, so there is one
place where a default lives and one place to extend. The other verbs are presets over it:

| verb | draws |
|---|---|
| `chart d` | anything below, fully specified |
| `plot v` · `plot (v;W;H)` | one line series (both original shapes still work) |
| `plots (a;b;c)` · ``plots `a`b!(x;y)`` | several series, with a legend |
| `xyplot (xs;ys)` | y against a **real x axis**, so a curve may double back |
| `scatter (xs;ys)` | points, unjoined |
| `step v` · `area v` | piecewise-constant; filled to the zero line |
| `hist v` · `hist (v;nbins)` | a binned distribution |
| ``barh `a`b!3 7`` | labelled horizontal block bars, for categories |
| ``heat `a`b!(r1;r2)`` | a matrix as truecolour cells |
| `spark v` | **returns** a one-line string, to embed in a row of text |

`chart` accepts `y x w h ylim xlim grid axis legend colour title xlabel ylabel names col style`.
`style` is per series (line / scatter / step / area), `col` is a per-series 256-colour code, and
`colour:2`, the default, emits ANSI only when stdout is a terminal, so a piped chart stays
plain text.

**The axis is snapped, not padded.** The view is the data's own range rounded *outward* to a
1/2/5 boundary, so ticks land on numbers a reader decodes without arithmetic. Raw min/max pins
the extremes to the frame, where they read as clipped; a fixed percentage pad lands the axis on
values like `7.31942`. Snapping alone is not enough either: a series spanning −14..14 snaps to
a step of 10 and lands on a −20..20 axis, throwing away 30% of the height, so the axis walks
*down* the 1/2/5 ladder while the snapped range exceeds the data range by more than a third.
The label step is computed separately from the snapping step, so tightening the view cannot
flood the gutter with a label on every row.

**More points than pixels are drawn as an envelope.** Past roughly `4W` points, each pixel
column is drawn as the min→max range of the points falling in it rather than by joining
consecutive points. One vertical segment per column keeps every spike and cannot fill the box
in solid. A 200,000-point random walk is now legible. The envelope needs a non-decreasing `x`,
so parametric curves that double back, a Lissajous figure or a spiral, detect that and fall
back to segment drawing automatically.

Also new: a frame with tick marks (`┤` on the value axis, `┬` on the x axis), gridlines
(`grid:1` horizontal, `grid:2` both), per-series colour with a legend, titles and axis labels,
and per-series `x` vectors, which is what lets a 50-tick moving average line up with the price
it was computed from instead of being stretched across the same index range.

Gridlines live in their own plane, and any cell carrying data drops its grid dots, so a
gridline can never be mistaken for a data point. Nulls and infinities are skipped when the
extent is computed, so one bad tick cannot flatten every other series into a single row, and a
segment with both endpoints off the same edge is dropped rather than clamped, since clamping paints
a false flat line along the frame.

The `plt` kernel still accepts the original `v` and `(v;W;H)` forms and still answers them with
the unframed canvas, which is what `examples/graphs.k` builds its hand-drawn rasters on. Its
scratch planes moved from a fixed 12,000-byte stack buffer to the arena.

`examples/graphs.k` is now a 31-chart tour in five parts, and `test-ext.k` gained 17 chart
tests covering geometry, the legend and title rows, the envelope path at 10⁶ points, an
all-null series, a zero-range series, an empty series, explicit limits and every style.

**`plot` itself now takes multiple series**, not just `plots`: `plot (a;b;c)` or a dictionary
draws one labelled line per column. `exec` was extended to match: `exec px,ask from t` returns
a `` `px`ask `` dictionary of columns (a single column still returns the bare vector), where it
used to concatenate them into one vector, so `plot exec px,ask from trades taq quotes` draws a
line for each. **A time-of-day axis renders as `HH:MM:SS`** on round clock boundaries (`09:30`,
`10:00`, …) rather than raw milliseconds; the tick labels are packed so they never overlap.

### Documentation

`docs/CHANGELOG.md` (a stub that only pointed here) and `docs/AUDIT-1.9.md` (a point-in-time
report on a superseded release) are removed, as are the two generated benchmark dumps
`bench/baseline_before.md` and `bench/comparative_results.md`, the latter regenerated by CI
on every run. Every reference to them has been updated rather than left dangling.

### Infix notation for the two-argument library dyads

The join family and the set/search dyads can now be written **infix**, exactly as
in q, instead of only in bracket form:

```q
2 3 9 in 2 3 4          / 1 1 0        (was: in[2 3 9;2 3 4])
5 within 3 9            / 1b           (was: within[5;3 9])
t lj kt                 / left join    (was: lj[t;kt])
`sym xasc t             / sort         (was: xasc[`sym;t])
"/" sv `a`b`c           / join         (was: sv["/";`a`b`c])
1 2 3 except 2          / 1 3          (was: except[1 2 3;2])
```

The infix set is a curated list of Amber's two-argument dyads: `in within like lj
ij uj aj aj0 wj wj1 pj ej cross inter union except ss sv vs xasc xdesc`. The parser
change extends the same mechanism ngn/k already applies to every *unicode*-named
identifier (which were always infix) to these ASCII names. **The bracket form still
works unchanged**, `f[x;y]` and `f x` too, and a name is left an ordinary lvalue
when it is being defined or amended (`in:{…}` still assigns), so nothing that
worked before breaks. Lambda literals are **not** made infix: `f
{lambda} x` must keep meaning `f({lambda}[x])`, and a purely syntactic parser cannot
tell that apart from `noun {lambda} noun` the way q's type-aware one can. Verified
against the reference: `x in y`, `x within y`, `t lj kt` and the rest produce output
identical to q and to the bracket form (`test.k`, 12 cases).

### Bare qSQL now works in a loaded `.k` file: no `sel"…"` wrapper

`select … by … from … where …` (and `exec` / `update` / `delete`) previously worked
**bare** only on the interactive input line; inside a script you had to wrap it in
`sel"…"`. The C loader (`bsl`, `src/m.c`) now runs every file it loads through the
same qSQL rewriter the REPL uses (`qrwf` / `qtry`, `qsql.k`), so a `.k` file loaded
once the standard library is up gets the identical bare-qSQL treatment:

```q
/ in a .k file, after the stdlib is loaded:
select sum px by sym from trades where px>100      / just works -- no sel"..."
```

The rewrite is line-by-line (matching the REPL), guarded by an `` `ERR`` sentinel so
a rewrite failure can never corrupt a script, and gated so nothing changes until
`qsql.k` defines the rewriter (the bare interpreter and the bootstrap are
untouched). A non-qSQL script is passed through byte-for-byte. (`test_qsql.k` +
`tests/test_qsql_script.sh`.)

### Fixes (both were tracked in `docs/MISSING.md §14`)

- **`&()` (where on a literal empty generic list) returned `,!0` instead of `!0`.**
  `whr`'s generic-list branch (`src/v.c`) ran its nested-grouping K expression on a
  bare empty `()`, which also has type `` `A``, instead of recognising "zero
  elements, nothing to do". It now short-circuits an empty generic list to an empty
  int vector, byte-identical to `&!0`. This was silently affecting `ss` and any qSQL
  path that built a literal empty `()`. (`test.k`, 5 cases.)
- **A bare `/` line opening an unterminated block comment silently truncated the
  file.** A `/`-on-its-own-line block comment with no closing `\` line ran to EOF and
  exited 0 with no diagnostic, quietly dropping the rest of the file. It now raises
  a clean parse error. Properly-closed `/ … \` blocks and trailing `/ …` line
  comments are unchanged. (`tests/test_comments.sh`.)

### REPL: bracketed paste and an optional status bar

- **Bracketed paste.** The native line editor (`src/ln.c`) now enables bracketed
  paste (`ESC[?2004h`). Pasting a multi-line script runs it **line by line, exactly
  as if each line were typed**, so inline (`x:1 / c`) and full-line (`/ c`)
  comments work, and bare qSQL in a pasted line is rewritten just as at the prompt.
  The first pasted line submits immediately; the rest are queued and drained under
  the prompt. (Whole-block `. text` eval was rejected: it raises `'limit` on a
  multi-statement string.) Paste mode is torn down on every exit path.
  (`tests/test_paste.py`, pty-driven.)
- **Optional Claude-Code-style status bar, `\sb`.** Off by default (the default
  REPL is byte-for-byte unchanged and every terminal test still passes). `\sb`
  sets a DECSTBM scroll region and paints a **two-line bottom panel**: a muted bar
  with a coral-accented `✻ amber 2.0.0` brand and key hints, and a live info line
  under it (the last command's wall-time, then a digest of your workspace tables).
  `src/ln.c` OWNS the rendering: a new `am_ln_statusbar()` fed by repl.k through
  the `` `sbb`` verb — so the panel survives **Ctrl-L, `\clear`, a resize and every
  keystroke**, and the atexit hook releases the scroll region on **every** exit
  path (`\\`, Ctrl-D, a crash). Standard Unicode only (`✻ ↑ ↓ ·`), with no Nerd Font
  needed; truecolour palette degrades to the nearest 256-colour cell.
  (`tests/test_statusbar.py`, pty-driven.)

### Also

- Grouping a table **by a symbol column** is now ~19&times; faster: `group`
  (`src/o.c`) groups symbols by their interned 4-byte id instead of lexically
  string-sorting them. Same partition, byte-identical first-appearance key order;
  `select … by sym` on 1M rows went 587&nbsp;ms → 34&nbsp;ms, measured on Amber's own before/after
  (`docs/BENCHMARKS.md`, and the benchmarks page on the site). (`test.k`, 6 cases.)
- Right-to-left evaluation of a function's bracketed arguments (already the case,
  and matching q) is now pinned by side-effect-based regression tests, together
  with nested/chained-bracket results, so a parser change can't silently flip them
  (`test.k`, 7 cases).

## 1.9.6: `libamber.so`, the out-of-process seam

### What this release is

1.9.5 gave the engine a seam for extending it **in process**: drop a `.c` file into
`ext/`, rebuild, and it plugs itself in through `src/ext.h` without a line of `src/`
being patched. That covers everything written in C. It covers nothing written in
Python, Go, TypeScript or anything else, and a columnar engine that cannot be
reached from a notebook, a dashboard or a gRPC service is an engine nobody outside
this repository can use.

So this release adds the matching **out-of-process** seam, and adds it in the
smallest shape that could work: one build flag, one export map, one new section of
an existing header, and one test file.

```
./build.sh                 ->  ./amber          (byte-for-byte unchanged)
./build.sh --shared        ->  ./amber + libamber.so
./build.sh --shared-only   ->  libamber.so
```

### The C API (`src/ext.h` §6, `src/ext.c`)

About sixty entry points, all named `amber_*`, all taking and returning C99
builtins or an opaque 64-bit handle. Nothing in the header, or in the core build,
mentions Python.h, an Arrow header, gRPC or any other consumer's world.

- **lifecycle** `amber_init` (optionally loading the `.k` standard library),
  `amber_shutdown`
- **evaluation** `amber_eval_str`, `amber_eval_qsql` (bare `select … from …`
  accepted verbatim, via `qsql.k`'s own rewriter), `amber_call` (native arguments,
  no string round trip), `amber_last_error`, `amber_set_diagnostics`
- **ownership** `amber_retain` / `amber_release`, with the rule stated once: a
  function that *returns* a value returns one you own, a function that *takes* one
  borrows it
- **the zero-copy seam** `amber_get_vector_ptr` hands back the engine's own column
  payload, with its type, length and element width **in bits** (bool vectors are
  bit-packed)
- **tables and dictionaries**, **constructors** for pushing data back in, the
  **Arrow C Data Interface** (including a caller-allocates form that leaves nothing
  to free), **rendering** (with an ANSI-stripped variant), and `amber_plugin_load`

### Three decisions worth recording

**The executable did not change.** The shared library is a separate object set
(`-fPIC -Dshared`), not a relink of `o/*.o`. Position-independent code and the TLS
model below both change code generation, and sharing objects would have silently
pessimised `./amber`, the one thing this repository will not trade away.

**Only `amber_*` and `am_ext_*` are exported** (`src/libamber.map`). The engine's
internals are called `mr`, `su`, `us`, `err`, `run`, `add`, `sub`, `pk`, `cpl`.
Those are perfect inside one static binary and a collision waiting to happen inside
a library loaded next to NumPy, libarrow and libpython. Everything else is now
absent from the dynamic symbol table.

**Thread-local storage drops to global-dynamic in the shared build only.** This is
a correctness fix, not a tuning choice. Initial-exec TLS is resolved out of the
static block the loader sizes before `main()`; a dlopen'd library borrows from a
small surplus reserve and fails *nondeterministically*, with `cannot allocate memory in
static TLS block`, depending on what else the host process imported first.
`./amber` keeps initial-exec and pays nothing.

### Also

- `amber_arrow_export_into` / a move-based `amber_arrow_import`, so a binding can
  allocate the two Arrow structs however it likes instead of being forced to
  `malloc` them because that is what this library happens to `free`.
- Dotted global names (`arrow.export`, `u.pub`) are reachable through
  `amber_call` / `amber_get_global`. The global table keys a namespaced global on
  the pair (namespace, name), so interning `"arrow.export"` as one symbol matched
  nothing, and failed with a bare `'value` and no hint as to why.
- `libamber.so` records a `SONAME`, so a process that loads it twice gets **one**
  engine rather than two silently independent ones.

### Verification

`tests/test_capi.c` holds 78 assertions, linked against the shared library exactly as a
satellite would link it: it includes `src/ext.h` and nothing else from `src/`, and
never dereferences an `amber_value`. If it ever needs a second `-I`, the API is
wrong.

`tests/test_capi.sh` runs it twice: once at `-O2`, once under
`-fsanitize=address,undefined` with `detect_leaks=1`. Both legs are wired into
`tests/run_tests.sh` and into its `--asan` pass. The full suite (163 + 35 + 79
legacy assertions, the 309-case matrix, the 94-case qSQL matrix, the sort/window
suite, the peach verifier at 1 and 4 lanes, the C unit tests, the pty REPL suite,
the extension-seam round trip, and ~1,000 fuzz cases) passes unchanged, and passes
again under ASan + UBSan.

### The ecosystem this exists for

Six satellite projects, none of them mentioned anywhere in `src/`:
`python-amber` (zero-copy NumPy / pandas / Arrow), `amber-arrow` (a streaming
`ArrowArrayStream`, the `amberd` query server, and an Arrow Flight daemon),
`amber-jupyter` (a kernel where Amber and Python cells share one process and one
heap), `vscode-amber` (highlighting and a standalone LSP), and
`grafana-amber-datasource` and `amber-flame` (live dashboards, and a profiler).

## 1.9.5: the REPL owns the terminal, with native line editing and the end of `rlwrap`

### The bug

Amber's REPL had no line editing. The documented workaround, since 1.7, was to start it under
`rlwrap`, which gives any line-oriented program readline history and arrow keys by running it on
a pty. That works only for a program that reads **whole lines in canonical mode**. As soon as a
program takes the terminal into raw / non-canonical mode and reads single keypresses, rlwrap is
doing nothing for it, and says so, at an unpredictable moment, across both `stdout` and
`stderr`, most often immediately after an error report:

```text
rlwrap: warning: rlwrap appears to do nothing for amber, which asks for
single keypresses all the time. Don't you need --always-readline
and possibly --no-children? (cf. the rlwrap manpage)

warnings can be silenced by the --no-warnings (-n) option
```

Two things go wrong at once. The warning itself is interleaved into program output: it lands in
the middle of a diagnostic, or between a query and its result, and it is not filterable because
it arrives on both streams. And underneath it, two editors are driving one cursor: rlwrap's
readline believes it owns the line, Amber's redraw believes the same, and the display garbles:
characters echoed twice, the prompt repainted at the wrong column, `Ctrl-A` doing nothing.

### The fix: own the terminal, and stop wrapping

The root cause is not rlwrap's message; it is that terminal handling was split across two
processes that could not agree. 1.9.5 removes the split by giving the REPL its own editor and
taking the wrapper out of the picture entirely.

**`src/ln.c` / `src/ln.h`: a native single-file line editor.** ~700 lines of C99 + POSIX in the
linenoise tradition: raw `termios`, one visible line with horizontal scrolling, ANSI refresh.
No readline, no curses, no terminfo, no third-party code, nothing allocated on the keystroke path
beyond the line buffer. It provides character/word movement, `Ctrl-A/E/B/F/K/U/W/L`, `Home`/`End`,
`Del`, arrow-key and `Ctrl-P/N` history persisted to `~/.amber_history`, and Tab completion over
the workspace's globals, table column names, `\` commands, the Amber/K vocabulary and whole lines
already entered this session.

**`src/lnk.c`: the `` `rdl`` verb**, the editor's only interpreter-facing surface. `repl.k` now
reads its input through `` `rdl`` instead of a raw `read(2)` on fd 1, and `src/m.c`'s bare `rep()`
loop (`./amber` with no script) does the same.

**`./a` no longer invokes `rlwrap`.** The default path execs the interpreter directly, so the
warning cannot be produced. The single remaining path that touches rlwrap is the deliberate
`AMBER_NO_EDIT=1` fallback (a dumb terminal, an editor subshell, a screen reader) where Amber
reads whole lines in canonical mode and rlwrap is the right tool. Even there it is
invoked as `rlwrap -n -a`:

* `-n` / `--no-warnings`: no rlwrap diagnostic can ever be printed, whatever it concludes;
* `-a` / `--always-readline`: readline stays on when rlwrap cannot detect a prompt.

`AMBER_NO_RLWRAP=1` opts out of even that.

**And the engine stands down on its own, however it was started.** Fixing the launcher only ever
helps the one launch route the launcher controls, and that is not how people start Amber. A shell
alias left over from 1.9.4 (`alias amber='rlwrap amber'`), a wrapper script, a tmux or `.desktop`
entry, or the `rlwrap ./amber repl.k` line the old `docs/AMBER.md` recommended: every one
of those still produced the warning on the first error, because the binary had no defence of its
own. It does now:

`am_ln_under_rlwrap()` (src/ln.c) detects a parent `rlwrap` or `rlfe` by **process lineage**,
rlwrap exports no environment variable to the program it wraps, so lineage is the only reliable
signal, walking up to four ancestors so an intervening wrapper script that does not `exec()`
cannot hide it. Linux reads `/proc`, macOS uses `sysctl(KERN_PROC)`, anything else falls back to
a single `ps`. The walk runs at most **once** per process and only after stdin is already known to
be a terminal, so a pipe, a here-doc or a CI job never pays for it; a platform whose lineage
cannot be read answers "no wrapper" and behaves exactly as before.

When it fires, `am_ln_interactive()` returns 0 and Amber reads whole lines in canonical mode,
exactly as 1.9.4 did. **Standing down is the correct answer, not a concession:** rlwrap's warning
is legitimate, because two line editors cannot share one cursor, and the user under rlwrap still gets
full readline editing and history. Nothing is lost, the warning cannot be printed, and the redraw
cannot garble. A single explanatory line goes to stderr once per session, so a user who wanted
rlwrap learns that Amber has an editor of its own:

```text
amber: started under rlwrap -- leaving line editing to it.
       amber has had its own editor since 1.9.5: start it with ./a (no rlwrap) to use that instead.
```

Two overrides, for the cases judgement should not be automatic: `AMBER_RLWRAP=1` forces the
stand-down for a wrapper Amber did not recognise, and `AMBER_RLWRAP=0` keeps Amber's own editor
under rlwrap regardless (the pre-fix behaviour, warning included).

**On no path, whether launcher, alias, wrapper, or bare `rlwrap ./amber repl.k`, can an rlwrap message
now reach a session.** The build flags make no difference to any of this: a portable build and an
`AMBER_NATIVE=1 ./build.sh` build behave identically, and `tests/test_repl_term.py` asserts it on
both.

### Terminal state is restored on every exit path

Raw mode is entered per line and left on every way out: normal return, EOF, `Ctrl-C`, `Ctrl-D`,
and an `atexit()` handler for anything else, so a crash or a signal cannot leave the user's
shell without an echo. `tests/test_repl_term.py` asserts this by comparing the pty's `termios`
byte-for-byte before and after a run, on both the clean-exit and the `Ctrl-C` path.

### Batch behaviour is unchanged, by construction

When stdin/stdout are not a terminal, or `TERM` is dumb, or `AMBER_NO_EDIT` is set,
`am_repl_getline()` degrades to a plain one-byte-at-a-time line read with the prompt still
printed, consuming nothing past the newline. `echo '2+2' | ./a`, here-docs, `./amber script.k` and
CI runs are byte-for-byte what they were in 1.9.4.

### `tests/test_repl_term.py`: seventeen pty-driven regression tests

Nothing here is mocked; every case runs the real interpreter on a real pty:

| test | asserts |
|---|---|
| `no_rlwrap_warning` | no `rlwrap:` output ever reaches a `./a` session |
| `error_still_reported` | the diagnostic that used to be interleaved still prints |
| `rlwrap_fallback_is_quiet` | `AMBER_NO_EDIT=1 ./a`, which *does* use rlwrap, is silent |
| `rlwrap_direct_is_quiet` | `rlwrap ./amber repl.k`, what the old docs taught, is silent |
| `rlwrap_launcher_is_quiet` | `rlwrap ./a`, an old shell alias, is silent |
| `rlwrap_*_repl_works` | and both still evaluate: the error prints, `2+2` is `4` |
| `rlwrap_note_shown` | the one-time explanation appears |
| `rlwrap_override_restores` | `AMBER_RLWRAP=0` brings the warning back, proving the detection is what silences it rather than luck |
| `rlwrap_force_stand_down` | `AMBER_RLWRAP=1` silences a wrapper we did not detect |
| `termios_restored_on_exit` | `termios` identical before/after a normal exit |
| `termios_restored_after_^C` | `termios` identical before/after `Ctrl-C` |
| `editing_ctrl_a_insert` | `Ctrl-A` + insert really edits (`99` → `1+99` → `100`) |
| `editing_ctrl_k_kill` | `Ctrl-A` `Ctrl-K` really clears the line |
| `pipe_is_unchanged` | piped input still evaluates and prints |
| `no_edit_pipe` | `AMBER_NO_EDIT=1` with a pipe behaves identically |
| `bare_repl_pipe` | `./amber` with no script reads through the editor too |

### Cross-platform build: the macOS/`-std=c99` failures

Three separate things broke a macOS build (and, in CI, an arm64 runner) while a Linux build stayed
perfectly green. All three are now fixed and guarded by the CI matrix.

**1. `MAP_ANON` vanished on Darwin.** `src/m.c`, `src/a.c`, `src/arena.c` and `src/trace.c` each
define `_POSIX_C_SOURCE` so that a strict `-std=c99` build still sees `PTHREAD_MUTEX_RECURSIVE`
and friends. On glibc that is harmless, since glibc keeps the BSD extensions visible anyway. On Darwin
it is not: defining `_POSIX_C_SOURCE` switches the headers into **strict POSIX mode**, which
*hides* every BSD extension, `MAP_ANON` among them. The result was source that compiles clean on
Linux and fails on Apple clang with `MAP_ANON undeclared here`. Every one of those four
translation units now opens with

```c
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE
#endif
#ifndef _DARWIN_C_SOURCE
#define _DARWIN_C_SOURCE
#endif
```

placed above the **first** `#include` of the file, not just above `<sys/mman.h>`, because any
system header may pull in `<features.h>` first and latch the mode for the whole compilation. All
three macros are purely additive: they only ever *unhide* declarations. (Checked rather than
assumed: this tree calls no `strerror_r`, `basename` or `qsort_r`, the three functions whose
semantics `_GNU_SOURCE` changes.)

`src/m.c` additionally normalises the spelling, since which of the two a platform exposes depends
on those same macros:

```c
#ifndef MAP_ANON
#  ifdef MAP_ANONYMOUS
#    define MAP_ANON MAP_ANONYMOUS
#  else
#    define MAP_ANON 0x20
#  endif
#endif
```

**2. `AMBER_NATIVE=1` could not build on Apple Silicon.** `-march=native` is x86 syntax; Apple
clang on arm64 rejects it outright. `build.sh` now *probes* the tuning flag exactly as it already
probed `-flto` and `-fopenmp`: it tries `-march=native`, then `-mcpu=native` (aarch64 GCC and
clang), and if neither is accepted it builds portable and says so in the banner. The documented
`AMBER_NATIVE=1 ./build.sh` line therefore succeeds everywhere instead of failing on every arm64
runner.

**3. `readlink -f` does not exist on macOS.** It is GNU coreutils; BSD readlink gained `-f` only
in macOS 12.3 (2022). Every script in the tree used it to find its own directory, so on any older
Mac `./a`, `./build.sh`, `./install.sh`, `demo.sh` and both test runners resolved to an empty path
and `cd`'d somewhere arbitrary. All six now use an `am_scriptdir` helper built on POSIX `readlink`
(no `-f`) plus `cd -P`, which behaves identically on macOS, Linux, WSL2 and BusyBox and still
follows a chain of symlinks. A CI job greps for any reintroduction.

### CI

`.github/workflows/ci.yml` is rebuilt around the platforms that broke:

| job | what it covers |
|---|---|
| `toolchains` | GCC 11/12/13 + Clang on Linux; builds, then compiles **every TU under strict `-std=c99`** and links it, the mode that exposes the feature-macro class of bug |
| `unix` | the real matrix: `ubuntu-latest` **and** `macos-latest`, each with **both** a GCC and a Clang. On macOS `gcc` is a Clang shim, so that leg installs a genuine Homebrew GCC and resolves its versioned name at run time rather than pinning `gcc-13` and breaking when Homebrew moves on. Builds with `AMBER_NATIVE=1`, runs the full suite, and runs the pty terminal suite separately |
| `sanitizers` | the whole suite under ASan + UBSan |
| `windows-wsl` | unchanged: Ubuntu userland inside WSL |
| `scripts` | shellcheck, a grep that fails the build if `readlink -f` reappears, and a check that the **executable bit is committed**; see below |

`rlwrap` is now installed on the Linux and macOS legs. It is a *test* dependency: without it the
rlwrap regression cases in `tests/test_repl_term.py` silently SKIP, so the regression they guard
would have gone unnoticed. `actions/checkout` is `@v4` and `actions/setup-python` is `@v5` with a
pinned 3.12, so a runner-image bump cannot quietly change what the suite runs on.

### `./install.sh`

Rewritten as a real installer rather than a build-and-alias script:

* **Toolchain detection.** With no compiler present it prints the exact package command for *this* system
  (`apt-get` / `dnf` / `yum` / `pacman` / `apk` / `xcode-select --install`) instead of a compiler
  backtrace. It also states that `make` is *not* needed, so nobody goes looking for it.
* **Shell detection.** Writes to the rc file the user's **login** shell reads, not the one the
  script happens to run under. `bash install.sh` from a zsh session used to append to `~/.bashrc`,
  which zsh never sources, so the alias silently never appeared. macOS bash gets
  `~/.bash_profile` (Terminal starts login shells); zsh gets `$ZDOTDIR/.zshrc`; fish is detected
  and told what to do by hand rather than handed bash syntax.
* **Idempotent.** The block is delimited by `# >>> amber >>>` markers and *replaced* on re-run,
  not appended.
* **Permissions.** Repairs the executable bit on every script in the tree first.

### The executable bit

Every script in the published repository was committed as mode `100644`, so a fresh
`git clone` followed by the README's very first command answered `bash: ./install.sh: Permission
denied`. The archive ships them `755`, `install.sh` repairs them, and the `scripts` CI job now
fails the build if the index regresses. When committing, the fix is
`git update-index --chmod=+x a build.sh install.sh demo.sh tests/*.sh tests/*.py`.

### Portability / correctness fixes carried in the same release

* **`src/m.c` compiles under strict `-std=c99` again.** `_DEFAULT_SOURCE` and `_POSIX_C_SOURCE`
  sat *below* `#include <stdio.h>`, which silently defeated both: `MAP_ANON` (used by `mm()`) and
  `PTHREAD_MUTEX_RECURSIVE` (glibc guards it behind `__USE_UNIX98`/`__USE_XOPEN2K8`) were hidden,
  so a strict C99 build did not compile at all. Both macros now precede the first system header of
  the translation unit. Neither changes a line of evaluation or memory logic.
* **`build.sh` passes `-Isrc`** and prunes object files whose source has gone, so a removed file
  can no longer be linked in forever from a stale `o/*.o`.

### New: the extension seam (`src/ext.h`, `src/ext.c`, `ext/`)

1.9.5 adds one small, neutral seam, with no AI, no network and no feature flags, so that an
out-of-tree package can add verbs, `\`-commands and editor behaviour **without patching a single
line of `src/`**. `build.sh` compiles `ext/*.c` (empty in a stock checkout) with the same flags
into the same binary; a package registers itself from a constructor:

| hook | effect |
|---|---|
| `am_ext_verb("xyz", fn)` | register a backtick verb at runtime; `sym1()` consults the registry before its built-in table |
| `am_ext_bs` | claim a `\`-command ahead of the "unknown `\cmd` runs a shell command" fallback |
| `am_ext_hint` | supply inline ghost text in the editor, never inserted until the user accepts it |
| `am_ext_complete` | add Tab candidates before the built-in lexical sources |
| `am_ext_startup` | run once, lazily, when the REPL first reads a line |
| `am_ext_usage` / `am_ext_banner` | append to `--help` / the banner |

On the Amber side, `repl.k` loads `lib/ext.k` whole-file at startup if it exists, trapped and with
diagnostics off, and offers the optional `ext.pre` / `ext.post` / `ext.err` / `ext.raw` /
`ext.tag` hooks. `tests/ext_probe.c` exercises every hook and `tests/test_ext_seam.sh` installs
it, verifies it, and uninstalls it again, asserting the engine is byte-for-byte stock afterwards.

`AMBER_EXT_ABI` (currently `1`) is bumped only when an existing hook changes shape; an installer
should check it before copying files in.

### What is *not* here

This repository is the engine. It contains **no AI code, no HTTP client, no model backend and no
outbound network calls of any kind**. The optional
[`amber-ai`](https://github.com/bonucciandrea/amber-ai) package (local, offline,
schema-aware completions and `\ai` diagnostics) is a separate repository that installs into an
existing Amber through the seam above, and is not required by, referenced by, or linked into
anything here.

### Upgrading from 1.9.4

Nothing to do beyond rebuilding.

* If you have `alias amber='rlwrap amber'`, a wrapper script, or `rlwrap` in a `.desktop` /
  systemd / tmux launcher, **remove the `rlwrap`**. Amber no longer needs it. You no longer
  *have* to remove it (the engine detects it and stands down quietly), but you will keep getting
  rlwrap's editing rather than Amber's, and Amber says so once per session.
* `~/.amber_history` is created on first interactive use; delete it any time.
* `AMBER_NO_EDIT=1` restores pre-1.9.5 read behaviour if you need it.

---

## 1.9.4: one error, one report, with Rust-style diagnostics across every category

### Errors print once
An error used to be reported **twice**: `eS()` rendered the Rust-style report to stderr at error
*creation* time, and then the legacy ngn/k caret block accumulated in `b[]` was dumped to stderr
again on the way out (`epr()` for a script, `onerr` in `repl.k` for the REPL). Every failing
script showed the same failure in two different formats, back to back.

`b[]` is **unchanged**: it is what `.[f;args;handler]` hands a trap handler and what
`` `err`` returns, a documented and test-covered contract. What changed is that a new flag
(`amdiagshown`, set by the renderer, cleared when an error starts or is consumed) tells `epr()` to
stay quiet when a rich report has already been shown, and `repl.k`'s `onerr` to skip its
descriptive echo. With diagnostics off (`AMBER_DIAG=0` / `` `diag 0``) the compact form is printed
exactly as before, so nothing is ever silently swallowed.

### Every category has a code, a title and actionable help
`E0001: evaluation error` and `= help: the caret marks the offending token` are gone. `src/e.c`
now carries a catalogue keyed by the category name that `err0()` already writes into the error
buffer, so the lookup needed no new plumbing through the interpreter:

| Code | Category | Title | Raised when |
|---|---|---|---|
| `E0101` | `value` | Undefined variable or value | A name is referenced that is not bound in any enclosing scope |
| `E0102` | `type` | Type mismatch or invalid operand type | A primitive was handed an operand type it has no case for |
| `E0103` | `length` | Vector length mismatch | Conforming operands have different counts |
| `E0104` | `domain` | Out of domain operation | The value is outside the operation's mathematical domain |
| `E0105` | `parse` | Syntax or parse error | Unbalanced brackets, unterminated string, malformed expression |
| `E0106` | `index` | Index out of bounds | An index is negative or past the end |
| `E0107` | `rank` | Function rank mismatch | Wrong number of arguments for the function's rank |
| `E0108` | `limit` | Resource or allocation limit exceeded | Vector size, recursion depth or memory limit hit |
| `E0109` | `io` | Input/output failure | File or socket open/read/write failed |
| `E0110` | `stack` | Call stack depth exceeded | Recursion deeper than the interpreter stack allows |
| `E0111` | `compile` | Expression could not be compiled | Parses, but cannot be compiled |
| `E0112` | `nyi` | Operation not implemented for these types | Primitive has no implementation for these operands yet |

### The parser reports like everything else
`src/p.c` called `eQ()` directly, so a syntax error was the one category that still printed only
the legacy block. The renderer is now factored into `eD()` (raw source bytes in, report out) and
the parser calls it, so `E0105` looks like every other category.

### Underlines span tokens, and name them
A bare offset is widened to the whole token before rendering (`etok`): identifiers expand over
their full name, string literals over the whole literal, operators stay one character. So an
undefined `prices` is underlined `^^^^^^`, not `^`. The token is then named, promoted into the
title for undefined names (``Undefined variable `prices` ``), carried in the inline label
otherwise.

### Visual polish
* Gutter rows all place `|` in the same column, matching `rustc` exactly; line numbers are
  right-aligned and dimmed so they read as navigation, not content.
* Inline labels sit at the end of the underline row, so the explanation is on the same visual line
  as the thing it explains.
* Secondary spans underline with `~` in blue; the primary always wins where they overlap, so the
  fault site can never be masked by context.
* Palette moved to `src/ansi.h` and switched to the bright (9x/6x) variants, which stay legible on
  light terminals where plain `3x` red does not.
* SGR codes are emitted once per **run** rather than once per glyph. A six-character underline
  was previously six colour+reset pairs, which bloated captured output and made logs unreadable.
* `report_diagnostic_ex()` adds inline labels and a `= note:` line; `report_diagnostic()` is kept
  as a wrapper so existing callers are untouched.

### `` `dgn`` self-test extended
Now checks the full layout (code, title, locator, `^^^` primary vs `~~~` secondary, inline label,
help and note), that colour-off output contains **no** ANSI bytes at all, that every gutter bar
lands in the same column, and the complete category → code matrix, plus that an unknown category
reports absence rather than crashing.

### Validation
601 tests + `examples/peach_verify.k` (60) pass, C unit tests pass, fuzzer clean (1,629 cases),
and everything is clean under AddressSanitizer + UndefinedBehaviorSanitizer with leak detection,
including every diagnostic path.


## 1.9.3: binary serializer (`-8!`/`-9!`), binary IPC for `peach`, three `peach` bugs fixed

### New: compact binary serialization
`-8!x` encodes any K value into a contiguous byte vector (`tC`); `-9!y` decodes it back.
`(-9! -8! x) ~ x` holds for every supported shape, verified over 60 cases in the new
`examples/peach_verify.k`.

Amber's only wire format was previously TEXT: `` `k `` rendered a value and `` . `` reparsed it.
That could not represent everything (attributes were dropped, and nested empties and some
null/infinity edge cases do not reparse to themselves), and it cost a full format-then-parse
round trip on every transfer.

Format: a 4-byte `"AMB"`+version header, then one recursive node per value:

| shape | encoding |
|---|---|
| packed atoms (`ti` `tc` `tu` `tv` `tw` `tx` `tdt` `ttm`) | tag + `i32` value |
| symbol atom (`ts`) | tag + `u32` length + name bytes |
| ref-carrying (`tA` `tM` `tm`) | tag + attr + `u64` count + recursive children |
| symbol vector (`tS`) | tag + attr + count + per-element length-prefixed names |
| all other heap types | tag + attr + count + raw payload bytes |

Because the last case copies the payload verbatim and recovers the element width from the tag via
`Tw[t]`, bit vectors (`tB`, one bit per element) and the narrower date/time widths need no special
case, and **nulls and infinities survive exactly**, because they are just their bit patterns (`0N` is
`1<<63`, `0w` is the f64 infinity), never routed through a decimal formatter that could round.

Two details that are easy to get wrong and are covered by tests:

- **Attributes travel.** `_at(x)` (0=none, 1=`` `s``-sorted) rides in the attr byte of every heap
  node, so a sorted column arrives still flagged sorted and keeps the O(log n) binary-search path
  in `fnd()` on the far side instead of silently degrading to a scan.
- **Symbols are shipped by NAME, not by id.** Symbol ids are process-local: a forked `peach`
  worker can intern a symbol the parent has never seen, so raw 32-bit ids would decode to the
  wrong name (or garbage) in the parent. Every symbol is written as its name and re-interned with
  `us()` on the way in.
- **Empty general lists keep their type witness.** `()` is allocated with room for one element,
  count forced to 0, and slot 0 holding an empty `tC` (`aA0`); `mtc_` compares that witness
  because it loops `xn|!xn` times. The encoder therefore writes `max(n,1)` children for every
  ref-carrying type, or `(-9!-8!())~()` would be false.

`-9!` parses untrusted bytes, so every read is bounds-checked, the recursion is depth-limited, and
a truncated, corrupt or over-long buffer yields a clean `'domain`: never a read past the end and
never a half-built object left unfreed. Lambdas and projections (`to`/`tp`/`tq`/`tr`) are
**not** supported and raise `'type`: serializing a closure means serializing its
captured environment and bytecode, which is a much larger feature than a data wire format.

`-8!`/`-9!` occupy the negative-integer `!` slots, exactly as in q. Only `-8` and `-9` on a
genuine integer atom are intercepted; every other left argument, negative ones included, and
every char atom still reach `mod()` unchanged, so no existing `!` behaviour moves.

### `peach` now uses the binary wire, and three bugs are fixed
`src/i.c`'s worker previously wrote `kst(r)` (text) and the parent ran `val(rda(...))`. Workers
now write `-8!` bytes and the parent decodes with `-9!`. The parent's collection loop was one
line, and it had three distinct defects:

1. **A leak, and quadratic copying.** `out = cat(out, part)`, where `cat` is `A2(cat,cat11(xR,y))`: it
   bumps `out`'s refcount and hands that *extra* reference to `cat11`. The caller's own reference
   to the previous accumulator was never released, so every chunk past the first leaked an entire
   result vector. The surviving refcount also made `MINE(out)` false inside `aa()`, so the append
   could not grow in place and reallocated the whole accumulator each time, so O(total²) copying on
   top of the leak. Fixed by calling `cat11` directly, which **owns both** arguments: nothing is
   left holding a stray reference and `out` stays uniquely owned, so the append extends in place.
   (Bumping and then releasing, `cat` plus `mr(old)`, plugs the leak but keeps the refcount at 2
   during the call, so it would still reallocate every chunk.)
2. **Worker exit status was discarded.** `wait4(pid, 0, 0, 0)` ignored the status word, so a
   worker that died on a signal or exited non-zero was indistinguishable from success, and the parent
   saw a short pipe and produced a **silently wrong result**. The status is now inspected
   with `WIFEXITED`/`WEXITSTATUS`/`WIFSIGNALED` and any failure becomes a clean, trappable
   `'worker error in peach`.
3. **Unvalidated decode.** `val(rda(...))` assumed the pipe held a parseable value. `-9!` returns
   0 on a truncated or corrupt buffer, and that is now treated as a worker failure rather than
   dereferenced.

Every child is still waited for even after a failure is detected, so no zombie is left behind and
no pipe fd is orphaned (`rda()` closes its own read end).

Measured on this 2-core sandbox, `peach` over 500,000 items under `AMBER_THREADS=4`: **~23 ms**,
with total reserved heap **identical** before and after three further passes (1,073,741,824 bytes
both times) and a peak RSS of **11.5 MB**. Before the fix the same loop grew without bound.

### New: `examples/peach_verify.k`
A runnable verifier (also suitable for CI, since it exits non-zero on any failure) covering the
serializer round trip across every supported shape, attribute preservation, malformed-input
rejection, `peach` result-shape equivalence against serial `'`, the 500k scaling/flat-memory
check, and worker error propagation including that the interpreter is still usable afterwards.
**60 tests, 0 failures.**


## 1.9.2: O(n+m) integer lookup, vectorised reductions, cache-line alignment

### `?` (find) no longer scans its left argument per probe
`x?y` on integer vectors was `fLL`/`fIL`/..., a LINEAR SCAN of `x` for every element of `y`, i.e.
**O(#x · #y)**. The comparative suite's inner join, 1M left keys probed against 1,000 sparse
right keys, was therefore 500M comparisons: **180.95 ms, 126x the C baseline**, Amber's worst
cell by a wide margin.

`src/f.c` now builds an index over `x` once and answers each probe in O(1), in whichever of two
shapes fits the data:

- **Direct LUT** when the key *range* is small (≤ 64K slots, so the table stays L2-resident):
  `lut[v-lo] = i`, no hashing at all. This is the case the 256-entry byte path (`fndGx`) already
  handled; it now covers `tH`/`tI`/`tL` too.
- **Compact open-addressed hash** otherwise. A flat table is the wrong shape for a *sparse*
  domain: the benchmark's 1,000 keys span a ~1e6 range, so a direct table is 4 MB and every probe
  is an L3/DRAM miss, measured at 28 ms, only 7x better than the scan. Sizing the table to the
  key *count* instead (2·m rounded up, 24 KB here) keeps it in L1 and probes ~10x faster again.

Both fill **backwards**, so the lowest index wins and `?`'s first-occurrence semantics are exact.
Neither is built unless it beats the scan it replaces, and `` `s#``-sorted `x` keeps its existing
O(log m) binary search, so this is a pure fast path. Verified against an unmodified 1.9.1 binary
over 28,429 result lines spanning ranges above and below the LUT cap, negative and 2e9 offsets,
nulls, self-find and atom find, byte-identical throughout.

### Reductions vectorise
`+/` over floats was a serialised `v += p[i]` chain running at ~3.5 cycles/element, the latency
of `addsd`. The compiler may not reassociate it, because IEEE addition is not associative. `sumF`
in `src/3.c` now keeps **four independent partial sums**, which breaks the dependency and lets the
vectoriser issue one wide add per group; the integer `addf*` kernels carry `omp parallel for simd
reduction` hints (`build.sh` probes for `-fopenmp`; without it the four-way unrolling still does
the work). Measured on 10M elements: `+/` **8.9 → 6.3 ms**, `+/x*y` **18.7 → 15.8 ms**.

This changes results for **inexact** float data by 1–2 ulp, always in the direction of *more*
accuracy, since pairwise summation beats a left fold (`+/100000#0.1`: 10000.000000018848 →
9999.999999995287, true value 10000.0). Exactly-representable data, including everything
`bench/SPEC.md` specifies, is bit-identical, as are `0n`, `0w` and `-0w`. It is the same
trade-off `simd.c`'s existing `simd_sum_f64()` already makes. All 601 tests pass unchanged.

### Array payloads are cache-line aligned
`HD` (the array header size, and therefore the alignment of every payload pointer) was 32, which
left every vector buffer exactly **32 bytes past** a 64-byte boundary, with `ptr%64 == 32` measured
for every allocation size, splitting a cache line on the first wide access of every array. `HD`
is now 64 and `an()`'s bucket-index constant moves with it; `ARENA_ALIGN` goes 32 → 64 to match.
All payloads are now 64-byte aligned (verified by probe). Because this touches the core buddy
allocator it was validated under **AddressSanitizer + UndefinedBehaviorSanitizer** across every
suite plus the fuzzer, clean.

### Not in this release
**Expression/loop fusion was not implemented.** Amber evaluates eagerly, so by the time `+/`
sees its argument the intermediate vectors already exist; fusing `+/ (y+2.5*x) @ & x>50` into one
pass needs a lazy or fusing evaluator, not a peephole match. A pattern-matcher narrow enough to
fit this release would have recognised essentially the benchmark expression and little else,
which is exactly what `bench/SPEC.md` forbids. The vector-arithmetic and group-by workloads are
therefore **unchanged** in 1.9.2. `|/` over floats also still round-trips through the
order-preserving `of1`/`of0` transforms (three passes and two 80 MB temporaries); collapsing that
into one pass is the clear next win for the reductions workload.


## 1.9.1: qSQL runs on raw column vectors; CBQN benchmarks fixed

### `select … by … from` no longer boxes a K object per row
`qby`, `xgroup` and `ij` all grouped and probed through `rows:{+. x}`, which flips a table's
column dict into **one boxed K value per row**. A 10-million-row `select … by …` therefore
allocated 10M transient objects in the refcounted heap purely so they could be hashed and thrown
away: 7.9 s of the 8.4 s such a query took, against **87 ms** for the native vector group-by
over the very same data.

The query layer now hands the **raw column vectors** straight to the C kernel's vector `=`
(group), `?` (find) and `@` (index) primitives:

- **`qgrp[t;b]`** (new, `amber.k`) returns `(key-value columns; group row-index vectors)`.
  A single-column `by` groups the column itself. A multi-column `by` is rank-encoded per column
  (`?x` distinct, `u?x` find) and mixed radix-style into one dense integer key, so distinct
  tuples still get distinct codes, with a `2^53` cardinality guard that falls back to the old
  path rather than risk a collision. Key **values** are recovered by indexing the raw columns
  with each group's first row, one gather per by-column instead of a flip over every row.
- **`ij`** rank-encodes both sides over one shared code space, so the probe is a native vector
  `?` on a flat integer vector. Single-key joins skip the encode and probe the raw key column.
- **`qproj`/`qrefs`** (new, `qsql.k`) narrow a table to the columns an aggregate can
  reach before `qby` materialises its per-group sub-tables. `atr` indexes *every* column it is
  handed, so on a wide table this stopped copying dozens of unread columns per group; the cost
  now scales with columns **used**, not columns **present**.

Group ordering is unchanged (first appearance), and the outputs are byte-identical to 1.9 across
a differential suite covering single- and multi-column `by`, `where`, `update … by`, `xgroup`,
single- and multi-key `ij`, and empty tables. The 94-case `tests/test_qsql.k` matrix passes
unchanged.

Median kernel ms, 10M rows, same machine. The 1.9.1 column is `bench/run_comparative.py
--runs 5 --warmup 2`; the 1.9 column is the same benchmark script run against an unmodified
1.9 checkout (median of 3 timed passes after 1 warm-up):

| workload | 1.9 qSQL | 1.9.1 qSQL | speed-up | 1.9.1 vs Amber array code |
|---|---:|---:|---:|---:|
| group-by (100 groups over 10M rows) | 8,171.7 | 330.8 | **24.7x** | 1.48x |
| inner join (1M rows against 1,000 sparse keys) | 3,858.9 | 199.7 | **19.3x** | 1.09x |
| vector arithmetic + mask | 107.6 | 102.2 | — | 1.19x |
| reductions (sum · max · dot) | 105.7 | 109.6 | — | 2.06x |

`arith` and `reduce` never touched `qby`; their gap over the array-primitive row is qSQL's fixed
per-call parse-and-compile cost, not a per-row cost, and is unchanged.

### CBQN benchmark scripts compile and self-time
Every `bench/queries/bqn_*.bqn` file failed to compile, so **every CBQN cell in the published
table was an error rather than a measurement**:

- **Identifier roles.** BQN takes a name's role from its first letter: an initial capital is a
  **function**, lowercase is a **subject**. The files opened with `N ← 10000000`, binding a
  number to a function-role name, and CBQN rejected the whole file up front with *"Role of the
  two sides in assignment must match"*. All data names are now lowercase (`n`, `m`, `kn`, `gn`,
  `chk`); only genuine functions (`Kern`, `Time`, `Arg`) are capitalised.
- **`•args` is now optional and safe.** Not every BQN environment binds `•args`, and the online
  REPL and `•Import`-ed scopes have no argv, and naming it directly there fails with *"Unknown
  system values: •args"* before a line runs. The reference now goes through `•BQN`, which keeps
  it out of the file's own compilation unit, wrapped in `⎊` (Catch) so "no arguments present"
  yields the documented default instead of a crash. The scripts run identically under
  `cbqn file.bqn`, under the harness (which passes no arguments), and pasted into a browser REPL.
- **Kernel timing.** The files now time themselves with `•MonoTime` and report `TIME_MS`, so the
  10M-element vectors are materialised *before* the clock starts. Previously CBQN had no clock,
  so the harness fell back to net-of-startup wall time and charged CBQN for data generation as
  well as for the query.
- The join uses `⊐` (Index of), the same lookup Amber spells `kr?kl`, instead of sorting and
  binary-searching with `⍋`.

CBQN now passes the correctness gate on all four workloads with answers exactly equal to the C
reference (`17187568834`, `2515218396283`, `260496190510`, `665380820688`).

### Version
`AMBER_VERSION` in `src/a.h` gains an explicit `AMBER_VERSION_PATCH`, so `./amber --version`,
the REPL banner and the WASM `amber_version()` export all report **1.9.1** from the single
source of truth.


### comparative benchmark suite rebuilt for cross-engine fairness

### Two shortcuts removed from the old suite
- **`+/!10000000` measured an O(1) closed form in Amber.** `src/3.c`'s `arf` constant-folds a sum
  over a *range* into `n(n-1)/2`, so the `vecsum` benchmark had Amber returning the answer without
  touching 10M elements while DuckDB, CBQN and ngn/k ran real reductions. All benchmark data is
  now materialised before the timer starts.
- **The join was really an array index.** With right keys `0..K-1`, every array language answers
  with a single gather while DuckDB still builds a hash table. Right keys are now sparse and
  unsorted (`(7919*j) mod 1048573`), which forces a genuine key lookup in every engine.
- **The old generator overflowed 53 bits.** `2654435761 * i` exceeds `2^53` for `i > 3.4e6`, so
  f64-only engines (Uiua, JS) would have silently generated *different data* from the int64
  engines. The multiplier is now `262147`, keeping every intermediate under `2^53`.

### New: `bench/SPEC.md`
The data model, the four workloads, the exact-arithmetic argument and the fairness rules are now
specified in one document that every engine implements. Every answer is an integer exactly
representable in float64, and every sum is over such integers, so the result is **independent of
summation order**: SIMD pairwise, Kahan and naive left-fold summation all agree bit-for-bit.
There is therefore no floating-point excuse for a mismatch.

### `bench/run_comparative.py` rewritten
- **Ten engines**: C (`-O3 -march=native`, the floor), Amber (array primitives), Amber (qSQL),
  ngn/k, CBQN, J, Uiua, NumPy, Julia, DuckDB.
- **Four workloads**: vector arithmetic + masking, reductions (sum/max/dot over 10M), group-by
  (100 groups over 10M rows), inner join (1M rows against 1,000 sparse keys).
- **Correctness gate.** Answers are compared *exactly* against the C reference; a disagreeing
  engine is printed as **WRONG** and its time is withheld. Each engine also emits a checksum of
  its input data, so a generator divergence is caught separately as **BADDATA**. `--fail-on-wrong`
  turns either into a non-zero exit.
- **Startup excluded.** Engines that can time their own kernel do so with a monotonic clock after
  warm-up passes; engines with no in-language clock are measured as *total − startup baseline*,
  with the baseline measured per engine from a do-nothing script. The table labels which mode
  produced each cell.
- **Amber is reported twice**: primitives (peer of K/BQN/J/Uiua) and qSQL (peer of DuckDB SQL),
  because publishing only the faster row would be picking the flattering comparison.

### `.github/workflows/benchmarks.yml`
Adds Uiua (release binary, cargo fallback), Julia (`julia-actions/setup-julia`, standalone
fallback), Python + NumPy, J (jconsole) and the native C baseline. Every install is
`continue-on-error` and exports its path via `$GITHUB_ENV` (`UIUA_BIN`, `JULIA_BIN`, `PYTHON_BIN`,
`J_BIN`, `C_BENCH_BIN`, …); a missing engine is reported as "not installed" instead of failing the
job. The workflow's `./amber -e '1+1'` smoke test (where `-e` is not an Amber flag and the call only
survived because of a trailing `|| true`) is replaced with `./amber --version`.

### Caveat recorded honestly
The Amber, NumPy and C implementations were executed and cross-checked during development: all
three agree exactly on all four workloads. The ngn/k files were additionally verified by running
them under Amber (same K dialect family). **CBQN, DuckDB, Julia, Uiua and J could not be executed
in the authoring environment**, so CI is their first real run. They are written defensively (one
file per workload, no argument parsing, no in-language timer where it was not certain) and the
harness reports a clear per-cell error rather than failing the job.

## 1.9: version unification, memory/UB audit, and a combinatorial test suite

### Version
- **One canonical version string.** `AMBER_VERSION` now lives in `src/a.h` and is the only
  place a release is bumped. `binfo` (`` `bi 0``) returns it as a 5th element, the REPL banner
  reads it from there (it was hard-coded `v1.7` while the README already advertised 1.9), and
  `amber --version` prints it.
- **`amber --help` / `-h` and `amber --version` / `-v` added.** `main()` previously treated
  `argv[1]` unconditionally as a script path, so `amber --version` tried to open a file called
  `--version` and failed with an `'io` error. `--help` also lists the full `\`-command reference.

### Bugs fixed: memory safety and undefined behaviour
- **Out-of-bounds stack read in `a8()` (amend), `src/a.c`.** The `MC()` calls copied a fixed
  8-slot's worth of argument pointers (40/48/56/64 bytes) out of the caller's `a[]` regardless of
  how many arguments were passed. `a` is not always an 8-element buffer, because `run()` (`src/b.c`)
  passes a pointer straight into its own dynamically sized stack frame, so every amend with
  `n<8` read past the end of live storage. Reproduced by AddressSanitizer as
  *dynamic-stack-buffer-overflow* on `test-fin.k` and four `examples/*.k`. Each copy is now
  clamped to the real argument count.
- **`NL` (the long null) was undefined behaviour.** `#define NL (1ll<<63)` shifts into the sign
  bit of a signed type. UBSan flagged it from 17 different sites across `a.c`, `h.c`, `p.c`,
  `r.c`, `f.c`, `s.c`, `c.c`, `i.c`, `3.c` and `csv.c`. Now `((L)(1ull<<63))`, same bits,
  defined semantics. The same treatment was applied to the remaining signed-shift sites in
  `1.c` (`neg`), `2.c` (`ozZ`), `3.c` (`mmmf`, `mxms`) and `p.c` (`pf`), and to `su()`'s
  `1<<31` in `m.c`.
- **Intentional integer wrap was undefined behaviour in the arithmetic kernels** (`src/2.c`,
  `src/v.c`). `aLL/aII/aHH/aGG`, `alL/aiI/ahH/agG`, the widest-width multiplies and `tilV()`'s
  packed-lane counter all rely on two's-complement wraparound, which `oZZ()`/`ozZ()` then detect
  after the fact, but signed overflow is UB, so the optimiser is entitled to assume it never
  happens and delete the very check that depends on it. All of them now do the arithmetic in the
  unsigned counterpart type: identical instructions, defined semantics.
- **Use-after-reset in the `` `simd`` self-test** (`src/a.c`). `arena_reset()` was called
  immediately after `arena_alloc()` and *before* the 400 009-element reference loop that wrote
  into the block, so every store landed in scratch the allocator had already rewound.
- **`memcpy(dst, NULL, 0)` in `run()`** (`src/b.c`): undefined per the `nonnull` attribute on
  `memcpy`; now guarded.
- **`arena_alloc()` bounds check could wrap.** `off + bytes <= a_cap` overflows for a large
  `bytes` on a 32-bit target (wasm32), silently passing the check and returning a short block.
  Rewritten as `bytes <= a_cap - off`, which cannot wrap. The overflow-block path got the same
  treatment, and `ajc()` now rejects an element count whose byte size would overflow `size_t`.
- **`arena_init()` leaked tracked overflow blocks** when a previous slab reservation had failed
  (`a_base == 0`), because it reset `a_over` to 0 without freeing the list.
- **`arena_used()` under-reported.** It returned only the slab bump cursor, ignoring live
  overflow blocks; it now counts both.
- **`ast_new()` / `ast_add_child()` dereferenced a possibly-NULL `arena_alloc()`** (`src/ast.c`).
  `ast_new()` now degrades to a static sentinel node, because returning NULL would only move the
  segfault, since all ~30 call sites dereference the result immediately.
- **`mmap()` failure test used a pointer-to-`char` cast** (`src/m.c`): `(L)p == (C)p`. Replaced
  with a plain `p == MAP_FAILED`.

### Bugs fixed: language semantics
- **A computed float null never matched the `0n` literal.** IEEE has no single NaN bit pattern:
  `0n` is the positive quiet NaN, but every NaN the FPU *computes* (`0%0`, `0w-0w`,
  `avg 0#0`, …) is the default NaN, which on x86-64 has the sign bit set. `~` compared bytes, so
  `(0%0)~0n` was `0b` even though both sides print as `0n` and both answer `1b` to `^`. `mtc_()`
  now compares float payloads value-wise with all NaNs treated as one value (only on the path
  where the byte-wise fast path has already failed, so equal data still costs one `memcmp`).
- **The float formatter printed `-0n`** for any computed NaN. A NaN has no meaningful sign;
  `sf()` no longer emits the leading `-` for it. `0%0` and `(-0w)+0w` now print `0n`.
- **`deltas` and `ratios` raised `'length` on an empty argument** (`amber.k`). `0,-1_()` is a
  one-element vector, so `x-0,-1_x` mismatched. Both now return the empty vector, as q does.
- **`sum`/`prd` of an empty FLOAT vector returned an integer.** `amber.k`'s wrappers
  short-circuit an empty argument to the literal `0`/`1`, dropping the float type that the
  underlying `+/`/`*/` reductions get right (`+/0#0.0` is `0.0`, but `sum 0#0.0` was `0`). This
  surfaced as `select t:sum px from none` producing an int column. Both now return `0.0`/`1.0`
  for a float argument.
- **`med` of an empty vector returned `0.0`** while `avg`/`dev`/`var` return the float null; it
  now returns `0n` like the rest of the aggregation family.
- **`qselect` was broken for more than one aggregation** (`amber.k`).
  `select a:sum px, b:max sz from t` built the dict `` `a`b!(210.0;6)`` and flipping it raised
  `'length`; the single-aggregate case only *appeared* to work because the each-result happened
  to be a one-item list. Each aggregate result is now joined onto `()` so an atom becomes a
  one-row column.
- **`select by sym from t` (a `by` clause with no projection) raised `'value`** (`qsql.k`). The
  `" by "` split never matched, because when the by-clause is the whole select-part it has no
  space in front of it; and even once split, an empty projection ignored the grouping entirely.
  `qsplit0` handles the position-0 case and the empty projection now aggregates each non-key
  column with `last`, matching q.

### New: `` `diag``, runtime control of the stderr diagnostic
Amber renders its Rust-style diagnostic at error **creation** time, so code that catches an error
with `.[f;args;handler]` has already had the full report splashed across stderr. That is right for
an interactive line and wrong for anything whose job is to provoke errors it then handles (a test
suite's must-raise cases, `protect`, a retry loop), which drowned the terminal in red for errors
it dealt with perfectly. `` `diag 0`` turns the report off and returns the previous setting;
`` `diag 1`` turns it back on. The compact caret text is untouched: it is buffered and still
handed to the trap handler and to `` `err``, so nothing is lost. The existing `AMBER_DIAG=0`
environment variable still works and now just seeds the initial value.

### Diagnostics
- **`\trace`'s "Arena peak" was always `0 B`.** It reported `max(used-before, used-after)`, and
  every arena consumer rewinds the slab before returning. `arena.c` now maintains a true
  high-water mark (`arena_peak()` / `arena_reset_peak()`) that survives `arena_reset()`.
- **`\trace` timings below one microsecond rendered as `0us`;** the formatter now prints
  `ns` / `us` / `ms` as appropriate.
- **`\trace`'s report box is square again**: the bar glyph is 3 bytes but 1 column wide, and the
  old `printf` field widths counted bytes, leaving the right-hand border ragged.
- The `` `arn`` self-test now exercises the arena **overflow** path it advertises. It
  asked for 1 MB against a >=16 MB slab (`arena_init(1<<16)` only rewinds an already-larger slab,
  it never shrinks it), so the overflow branch was never taken; it now requests
  `arena_capacity() + 64 KB` and also asserts that the peak survives a rewind.

### Dead code and duplication removed
- `src/3.c`: deleted the unused static helpers `minfB`, `maxfB` and `eqlsL`.
- `src/a.c`, `src/h.c`, `src/w.c`, `src/i.c`: removed unused / write-only locals (`m`, `p`, `u`)
  and a discarded expression value (`f>2&&close(f)`).
- **One canonical `lower_bound`.** `ajlb()` (`src/a.c`) and `wjlb()` (`src/i.c`) were the same
  contract under two names with different (branch-free vs branchy) codegen. Both join kernels now
  call the exported branch-free `amlb()`.

### Tests
- **`tests/harness.k`**: shared assertion harness (`t`, `tv`, `te`, `tk`, `hexpect`, `hreport`).
  Every assertion is trapped, so a failing or throwing case can never abort a suite or hide the
  cases after it.
- **Suites are self-locating.** `\l amber.k` resolves against the *current working directory*, so
  a suite written that way only runs from the repo root, so `amber /path/to/tests/test_matrix.k`
  died with a bare `'io`. Each suite now derives the repo root from its own script path
  (`` `argv 1``, the same trick `repl.k` uses) and runs from anywhere.
- **Suites exit non-zero on failure**, so CI and `tests/run_tests.sh` can gate on status as well
  as on the printed report.
- **`hexpect[n]` assertion-count guard.** In K, `f [a;b]` **with a space** is not a call: the
  parser reads `[a;b]` as a bracketed statement block and quietly builds a projection that is
  then discarded, with no error and no output, so the assertion never runs. An earlier revision of
  `tests/test_qsql.k` lost 42 of its 93 cases to exactly this **and still printed
  "ALL TESTS PASSED"**. Each suite now declares how many assertions it expects to record and
  fails if the number disagrees.
- **`tests/test_qsql.k` is written in the bare `select … from t` syntax** users type,
  put through the same `qrw` rewrite `repl.k`'s `line1` applies to every input line, instead of
  the `sel"…"` wrapper, so the suite exercises the rewriter and the query engine together, on
  the user's own code path. Section 9 asserts the explicit wrapper gives an identical answer.
- **`tests/test_matrix.k`**: 309-case combinatorial matrix: every primitive against every
  element type (Long / Float / Boolean / Char / Symbol / nested list / dict / table) at sizes
  0, 1, 10 and 100 000+, including the 99 999 / 100 000 / 100 001 / 250 000 sizes that straddle
  `PAR_THRESHOLD`. Cases assert invariants (shape, algebraic identity, vector-kernel-vs-scalar-
  reference agreement) rather than frozen literals.
- **`tests/test_qsql.k`**: 94-case qSQL matrix over the full clause lattice, multi-key `by`,
  empty / single-row / heavily-duplicated tables, the bare-qSQL rewriter, and malformed queries.
- **`tests/fuzz.py`**: malformed-input and deep-nesting crash fuzzer (unbalanced brackets,
  dangling adverbs, truncated qSQL, 20 000-deep nesting, out-of-range literals). Asserts a clean
  K error, never a signal or a hang.
- **`tests/run_tests.sh`**: one entry point for all suites plus the C unit tests; `--asan`
  rebuilds under AddressSanitizer + UBSan and re-runs everything, including the fuzzer.
- **The suites are quiet on success.** `tests/harness.k` calls `` `diag 0`` on load and restores
  the previous setting in `hreport`, so a run that provokes ~35 deliberate errors prints its
  summary and nothing else instead of ~35 full-colour diagnostic blocks. A case that fails
  unexpectedly still reports the error kind on its own FAIL line (`FAIL raised: 'length  <-
  deltas 0#0`), so nothing is hidden.
- CI (`.github/workflows/ci.yml`) now runs the new suites and the fuzzer on every push.

### separate, independently-tuned comparative benchmark query files
- **`bench/queries/amber_{vecsum,vecarith,groupby}.k`** added. `bench/run_comparative.py`'s
  Amber row previously reran the same `k_<id>.k` file used for the "K" (ngn/k) row. Amber now
  gets its own query file per workload, with a header comment on each documenting what
  engine-level optimization was tried, what it measured, and, for the ideas that didn't pay
  off, why not. See the README's
  [Comparative benchmark query files](docs/BENCHMARKS.md#comparative-benchmark-query-files) section
  for a summary, or the files themselves for the full detail.
- **`check_parity()`** added to `bench/run_comparative.py`: runs `amber_<id>.k` and `k_<id>.k`
  once each before the timed runs and compares their printed output, so a claimed speed win can
  never silently also be a wrong answer. Reported on stderr and prefixed onto the generated
  Markdown table.
- **Known engine bug found and documented** (not fixed here; see docs/MISSING.md): a `.k`
  comment line containing only a bare `/` with no trailing space or text silently truncates
  parsing of the rest of the file, with no error raised.

### removed the `\hl` syntax-highlight command
- **Removed** `src/highlight.{h,c}`, the `\hl <expr>` REPL command, and `tests/test_highlight.c`.
  `\hl` only ever colorized a line you explicitly ran (`\hl select ...` echoed that one line back
  with ANSI colour). It never highlighted your keystrokes *as you typed them*, which is what
  "REPL live syntax highlighting" means. Real live/incremental highlighting would
  require rewriting `repl.k`'s raw-keystroke input loop (a fragile, previously-regression-prone
  path in this project), which is a materially different and larger undertaking than a one-shot
  echo command, so it was removed rather than kept as something that doesn't do what its name promises.
  See [docs/MISSING.md](docs/MISSING.md) for this as a possible future direction.
- No other engine extension is affected: SIMD, the multithreaded vector engine, the bytecode
  disassembler, and the native CSV parser are all unchanged.

### `\ast` visualizer overhaul
- **Bug fixed: generic `<X-atom>` placeholders.** The previous formatter only understood five
  atom tags (symbol/int/long/float/char) and treated everything else -- multi-element data
  vectors (`1 2 3`, `` `a`b`c ``, `"hello"`, ...), verb/adverb atoms appearing bare (inside a
  hook/fork, or `\ast +` on its own), lambda bodies (`{x+1}`), and the `GAP` sentinel that marks
  a curried-away argument -- as an opaque "bare atom" and printed a useless `<v-atom>`/
  `<w-atom>`/`<o-atom>`/`<I-atom>`/`<S-atom>` placeholder. Every one of those shapes now gets an
  explicit, correctly-typed node: literal vectors preview their contents with a
  `(TypeName Vector[len])` annotation, scalars are labeled `Int64`/`Float64`/`Symbol`/`Char`,
  lambda literals show their real source text, and curried/partial applications (`1+`,
  `f[x;;z]`) render as an explicit **Projection** with a **Blank** node for the omitted slot.
- **Bug fixed: namespaced identifiers misread.** `.ns.sub` printed as `"ns.ns"` (a duplicated
  first segment) because the old code read a Symbol Vector's elements via `_A(v)[i]` (an 8-byte
  `A*`-stride cast) when Symbol Vectors store **packed 32-bit ids** -- reading through
  the wrong stride silently pulled back the wrong bytes. Fixed by reading through
  `(const I*)_V(v)` everywhere a Symbol Vector's elements are touched.
- **New: tacit-form annotations.** A 2-verb list `(f g)` is now an explicit **Hook**; a 3-verb
  list `(f g h)` is an explicit **Fork**; both are recognised by checking whether every list
  element is itself verb-like, rather than always rendering as a generic list literal.
- **New palette.** Verbs (bare, applied, curried, or the head of a call) render bold cyan;
  adverbs bold magenta; numeric/literal scalars bright green; variables/symbols yellow; the
  tree's Unicode connectors themselves dim gray. A combined glyph like `+/` is colour-split
  within one label (`+` cyan, `/` magenta) rather than picked as a single node colour.
- **Memory: arena-backed, not malloc/free.** The whole `ASTNode` tree built for one `\ast`
  invocation is now bump-allocated from Amber's real scratch region (`arena_alloc()`/
  `arena_reset()`, `src/arena.h`) instead of `malloc`/`calloc`/`realloc`/`free` -- the same
  region `src/csv.c`'s transient row grid and `src/trace.c`'s own diagnostics already use.
  `ast_free()` is now a documented no-op; `arena_reset()` in `ast_cmd()` does the real cleanup.
  (Amber has no symbol literally named `g_scratch`; `arena_alloc()`/`arena_reset()` *is* its
  scratch-arena API, used directly.)
- **Safety: recursion depth guard.** `ast_from_k()`'s walk now refuses to recurse past 64 levels
  and returns a synthetic "(max depth exceeded)" leaf instead, defense-in-depth alongside pk()'s
  own (tighter, ~60-level) parser nesting limit.
- **Tests:** a new `` `astt`` self-test builtin (wired into `test.k`, mirroring `` `arn``/
  `` `dgn``/`` `simd``/...) plus a new standalone `tests/test_ast.c` harness -- the latter links
  against the full interpreter (ast.c is inherently built on Amber's real parser/value
  representation, unlike `tests/test_simd.c`/`test_parallel.c`, which are
  dependency-free on purpose) and checks label correctness, a broad no-placeholder regression
  sweep, ANSI colour coverage for all five required categories, and that moderately deep (but
  parser-legal) nesting does not crash.
- **Honest scope note:** `\ast` still never compiles or runs the expression it's shown, with one
  pre-existing, unavoidable exception documented in `ast.h`'s file header -- `pk()` itself
  eagerly compiles lambda *literals* (`{...}`) at parse time (see `p.c`), so a compiled closure
  can appear as a leaf even in an otherwise-uncompiled tree. This module shows that closure's
  captured *source text*, never its bytecode (that remains `\disasm`'s job, `src/vm.{h,c}`).

### fix `peach` worker-count default
- **Bug:** `peach[f;y]`'s default worker count (`src/i.c`'s `peachNW()`) was a hardcoded `4`
  whenever `AMBER_THREADS` was unset, regardless of how many CPUs the host had. On a
  small box (e.g. 2 cores) this **oversubscribed**: forking 4 processes onto 2 cores made
  `peach` measurably *slower* than serial `` f'y `` through pure fork/context-switch overhead
  (observed: 0.55x–0.79x "speedup" running `examples/peach.k` in a 2-core sandbox). On a large
  box it left most cores idle.
- **Fix:** `peachNW()` now defaults to the actual online CPU count via
  `sysconf(_SC_NPROCESSORS_ONLN)` (new `peachCPUs()` helper in `src/i.c`), the same approach
  `src/parallel.c`'s `par_thread_count()`/`online_cpus()` already uses for the SIMD/vector
  engine, so the two parallel primitives in Amber now agree on what "auto" means.
  `AMBER_THREADS=N` still overrides explicitly and is unchanged. Verified: re-running
  `examples/peach.k` in the same 2-core sandbox went from ~0.55–0.79x ("speedup") to a real
  ~1.7x.
- **Cleanup:** removed two stale duplicate source files at the project root (`i.c`, `ar.c`),
  leftovers from before the `src/` reorganisation, byte-for-byte identical to their `src/`
  counterparts except for the fix above, never compiled by `build.sh` (which only builds
  `src/*.c`), and a source of confusion if edited by mistake.

### engine extensions (SIMD, parallel, disassembler, CSV)
- **SIMD vector kernels.** `src/simd.{h,c}`: AVX2 (x86_64), ARM NEON (`aarch64`, incl. Apple
  Silicon), and scalar C99 fallback implementations of `add`/`mul`/`sum` over `int64_t`/`double`
  arrays, selected at compile time. `src/arena.c`'s bump allocator now guarantees genuine
  32-byte alignment (`posix_memalign`, up from plain `malloc`'s 16-byte guarantee). Self-test +
  benchmark: `` `simd 0``. Build with `AMBER_NATIVE=1 ./build.sh` to activate AVX2 on x86_64
  (NEON activates unconditionally on `aarch64`).
- **Multithreaded vector engine.** `src/parallel.{h,c}` splits arrays above 100,000 elements
  across POSIX threads (`AMBER_THREADS` env var, same convention as `peach`), each chunk
  processed by the SIMD kernels above. Self-test + benchmark: `` `para 0``.
- **Bytecode disassembler (`\disasm`).** `src/vm.{h,c}`. Amber's compiler/VM already exists in
  `src/b.c` (AST is compiled to opcodes + a constant pool, then run on a real stack VM); this
  mirrors that opcode table byte-for-byte and decodes real compiled bytecode with a
  self-consistency check, rather than adding a second, disconnected VM. Self-test: `` `vmd 0``.
- **Native CSV parser.** `src/csv.{h,c}`: `` `csvr "path.csv"`` parses a file straight into a
  genuine Amber table (`flp(names ! cols)`, the same shape `([]…)` produces) via the arena
  allocator, with per-column type inference (Long/Float/Symbol), quoted-field handling
  (embedded commas, `""`-escaped quotes), and null-mapped empty cells. Self-test: `` `csv0 0``.
- **Test suite:** `test.k` grew from 158 to 161 assertions (one self-test call per module
  above); `tests/test_simd.c` and `tests/test_parallel.c` are new standalone C harnesses (no
  Amber dependency) for the SIMD and parallel modules.

### REPL diagnostics + cleanup
- **`\v` rich workspace inspector.** `src/inspect.{h,c}`: every currently-defined global as an
  ASCII table (Name / Type / Shape·Length / Memory), with a recursive deep-memory-footprint
  walker (`iv_deepsize`) and a structural table-vs-dict classifier (`iv_as_table`) since both
  share the `tM` heap tag in Amber.
- **`\ast` AST visualiser.** `src/ast.{h,c}`: a parse-only, colour-coded tree view of an
  expression (verbs bold cyan, binary ops bold magenta, variables yellow, scalars green, vectors
  cyan, function application bold blue, list literals bold green, block separators dim gray),
  built from the same shape-dispatch `cr()` uses to compile.
- **`\trace` execution profiler.** `src/trace.{h,c}`: 4-phase timing (parse / arena setup /
  execute / format) via `clock_gettime(CLOCK_MONOTONIC)`, a Unicode block-bar report, and the
  arena's peak scratch usage for that one evaluation. Runs the input through the same
  `qsql.k`/`qrw` rewrite the interactive prompt uses first, so tracing a table expression or a
  bare `select … from … where …` query renders and profiles correctly instead of failing to parse.
- **`\timer` removed.** An earlier execution-timer badge (`src/badge.{h,c}`) was tried and then
  explicitly removed at the request of the project owner; `\v`/`\ast`/`\trace` above are its
  replacements for workspace/perf visibility.
- **Cleanup.** Consolidated three copies of a `fmt_bytes()` helper (`inspect.c`, `trace.c`,
  `badge.c`) into `src/fmtutil.{h,c}`; consolidated a duplicated `C_RST` ANSI-reset macro
  (`ast.c`, `diagnostic.c`) into `src/ansi.h`; removed dead code (`diagnostic.c`'s unused `Span
  all`, unused `<string.h>`/`<stdint.h>` includes); fixed two feature-test-macro gaps
  (`_POSIX_C_SOURCE`/`_DEFAULT_SOURCE`) that broke a strict `-std=c99` build of `trace.c`/`m.c`;
  tree compiles warning-clean under `-Wall -Wextra -std=c99` (aside from pre-existing sign-compare
  noise from `a.h`'s `LH`/`TU` macros) and passes the full `test.k` suite (158/158).

## 1.9: Mac integration + HFT features
- **Native `aj` as-of-join kernel.** `aj`/`aj0` now compute their match indices in C
  (`src/a.c`, `ajc` + `ajlb`) instead of the per-row K `bin`. For each trade the kernel does a
  **branch-free `lower_bound`** (the comparisons lower to `cmov`, no data-dependent branches)
  over the trade's symbol-group slice of the sorted nanosecond timestamp column, returning the
  index of the most-recent quote on-or-before the trade (or null when the group is empty / no
  quote precedes the trade). `amber.k`'s `ajm` marshals `(qt; tt; groupBase; groupEnd)` and calls
  the `` `aj `` builtin; the pure-K reference is retained as `ajmK`. Correct on 64-bit ns
  timestamps, single-group (time-only) joins, absent symbols and before-first-quote rows. New
  tests in `test.k` (`ajNull`, `ajNoGrp`, `ajNs`).
- **HFT zero-allocation arena.** `src/arena.{h,c}`: a **thread-local 16 MB bump allocator**
  (`arena_init` / `arena_alloc` / `arena_reset` / `arena_free`, plus `arena_used`/`arena_capacity`)
  with a leak-free overflow path. Reserved at startup (`kinit`) and rewound once per evaluation
  cycle (`evs`), so the transient buffers produced while evaluating an expression come from a
  single pointer bump instead of `malloc`/`free`, keeping their latency jitter out of the hot
  path. The native `aj` kernel uses it for its transient match vector. Self-test builtin
  `` `arn `` (exercises bump / reset / the >slab overflow path); `test.k` asserts it.
- **Rust-style visual diagnostics.** `src/diagnostic.{h,c}`: a `Span` source-tracking struct
  (`src`, `start`, `end`, 1-based `line`/`col`) and a `report_diagnostic()` renderer that emits a
  Rust-compiler-style report: `error[CODE]: title`, a `-->` file:line:col locator, a gutter-aligned
  source line, per-span `^^^` underlines and a `= help:` note, ANSI-coloured when a colour terminal
  is present. The runtime error path (`src/e.c`, `eS`), through which all parse / type / domain
  errors funnel, routes them through the formatter **by default**, printing the report above the
  existing compact caret line; set **`AMBER_DIAG=0`** to suppress it and get the terse one-line
  errors only. One `getenv` per error, never on success. The source noun is copied to a bounded,
  NUL-terminated buffer before rendering (Amber char vectors are length-prefixed, not
  NUL-terminated). Self-test builtin `` `dgn ``; `test.k` asserts the rendered report's structure.
- **CRLF-safe REPL loader.** `repl.k` loads its `.k` library line-by-line; a Windows/CRLF
  checkout previously left a trailing `\r` on every line, which broke each definition (so e.g.
  `qsql.k`'s `qrw` never loaded and the REPL failed on the first input). The loader now strips
  `\r` per line (`{. x^(`c$13)}`), so the REPL works regardless of checkout line endings. A new
  **`.gitattributes`** additionally forces LF checkout of `*.k`/`*.c`/`*.h`/`*.sh` so the problem
  cannot recur.
- **Portability.** The tree builds warning-clean under both **gcc and clang** (portable C99 /
  POSIX; thread-local via `__thread`), on x86-64 Linux and Apple-Silicon macOS. Test totals:
  `test.k` 158, `test-fin.k` 35, `test-ext.k` 79 = **272**, 0 failures.

## 1.8
- **Table size footer.** A bare table / keyed table at the prompt now prints a
  `[N rows x M cols]` summary underneath the grid, dimmed. `N` uses thousands separators
  (`[1,000 rows x 4 cols]`). Row/col counts are the *true* totals (`#x` / `#cols x`), computed
  before the `CROWS` grid truncation, so a previewed million-row table still reports its full
  size. Implemented in `repl.k` (`fmt`/`ftr`, `comma`).
- **Error ergonomics.** The terse one-word error is expanded to descriptive text
  (`'length: operands have mismatched counts`, `'type: wrong type for this operation`, …) via a
  lookup over the core's 12 error kinds, while the REPL still prints the offending input line with
  the `^` caret under the failing operator/verb (the caret comes from the C core's `err`/`eQ`
  machinery). Implemented as a repl-local handler `onerr`/`edesc` in `repl.k`.
- **ANSI syntax highlighting.** Grid output (tables, keyed tables, dictionaries) is coloured for
  dark terminals with a vivid **256-colour, 14-hue per-column palette** (`PAL`): each column a
  distinct colour, headers bold white, nulls and the size footer dimmed; dictionary values keep a
  per-type tint. Colour is applied *after* width padding (ANSI is zero visual width), and a new
  `vlen`/`vstrip` strips ANSI before every column-width and header-underline computation, so
  alignment is exact. `COLOR:0` disables it globally. Implemented in `amber.k`
  (`amblk`/`amtab`/`amkeyed`/`amdict` + palette `CT`/`cwrap`/`ccol`/`ccell`); reached from the
  REPL through the existing `amfmt` call, so no cross-namespace globals are introduced.
- **Unicode table borders (`\grid`).** `\grid clean|rounded|sharp|heavy` toggles the table frame:
  `clean` (default) is the minimal dashed header rule; `rounded`/`sharp`/`heavy` draw a full box
  with curved / square / thick corners, `│`·`┃` column dividers and proper `┬┼┤`-style
  intersections. Borders are dimmed grey so colourised cells stay the focus; column widths are
  measured with `vlen` (ANSI stripped) and box segments repeat the multi-byte glyph per *character*
  (not per byte), so everything lines up around coloured data. Big tables truncate after `CROWS`
  rows with a dotted row inside the frame and the `[N rows x M cols]` footer below it. New `\clear`
  command clears the terminal (scrollback + screen). Border set in the root global `GRID`.
- **Grid polish.** Numeric and temporal columns are **right-aligned** (symbols, chars and strings
  stay left-aligned); the header underline is dimmed grey so data rows stand out; null sentinels
  (`0N`/`0n`/`0w`/blank) render faint grey. Float precision in grids is capped by a new **`PREC`**
  global (default 7 decimals; `PREC:0N` restores full precision), so a column of 14-decimal floats
  no longer sprawls. All applied after width padding, with `vlen` keeping alignment exact.

## 1.7
- **Native temporal types.** `date` (days since 2000.01.01), `time` (ms of day) and
  `timestamp` (ns since 2000.01.01) are now first-class C-level types with their own type
  tags. Literal syntax parses directly, so `2026.07.30`, `10:00:05.000` and
  `2026.07.30D09:30:00.000000000` are read as written, and values auto-display in their own format.
  Type-aware arithmetic: `10:00:00.000+00:00:05.000` → `10:00:05.000`, `date-date` → days,
  `date+n` → date, plus comparisons. String casts `"D"$`/`"T"$`/`"P"$`, accessors
  `year`/`month`/`day`/`dow`/`thh`/`tmm`/`tss`, and `` `i$`` to extract the raw value.
  Columns keep numeric storage (as q does) so `xasc`/`s#` and name-based `time`-column
  display continue to work. Implemented across `a.h` (enum + type tables + `TU`/`TP` macros),
  `p.c` (literal scanner), `s.c` (formatter), `2.c` (arithmetic), `c.c` (casts).
- **C-kernel window join.** `wj` moved from an interpreted per-row K loop to a C routine
  (`wjc` in `i.c`): a vectorised binary-search range probe per row plus a contiguous slice
  sweep for the standard reducers (`first last min max sum avg count`). ~2× faster in a
  throttled sandbox (more on real cores), bit-exact vs the interpreted `wjK` fallback for the
  non-floating reducers. Arbitrary aggregators fall back to `wjK`.
- **C-kernel `ema`**: the exponential moving average was an interpreted per-element scan;
  now a single O(n) C sweep (`emaC`), verified identical to the K version.
- **SIMD math.** Portable vectorization pragmas (`clang loop vectorize` / `GCC ivdep`) on the
  hot elementwise float kernels in `2.c`.
- **Terminal charting.** `plot` draws a numeric vector as a 2×4 **Braille** line chart
  (Bresenham into a bitmask canvas, min/max-scaled with Y-axis labels); `candle` draws an
  OHLC table as **Unicode candlesticks** with ANSI colour (green up / red down), box-drawing
  wicks and block bodies, one space between candles. Exposed in `sys.k`; C kernels
  `plotC`/`candleC` in `i.c`. See `examples/graphs.k` for a 13-chart tour.
- **Apache Arrow C Data Interface (zero dependency).** `arrow.export` / `arrow.import`
  interop with PyArrow / Polars / DuckDB over the stable Arrow C ABI with no `libarrow`
  linkage. `ArrowSchema`/`ArrowArray` structs are embedded in `a.h`; export is zero-copy
  (child `buffers[1]` alias Amber column payloads and a `release` callback `mr`s them);
  import parses format strings, applies validity bitmaps as nulls, and rebuilds a table
  (a copy, because Amber's inline object header precludes aliasing a foreign buffer). New file
  `ar.c`. Numeric widths, ranges and symbol (utf8) columns round-trip exactly.
- **Cleanup.** Removed the dead duplicate `gentq`; interpreted `wj` retained as `wjK`
  (arbitrary-aggregator fallback). Test suite now **267** (153 + 35 + 79), 0 failures.

## 1.6
- **Q-style grid preview.** `show t` (and a bare table/keyed-table/dict at the prompt) now
  prints only the first `CROWS` rows (default 20) followed by a `..` line, instead of dumping
  the whole thing. The cap is applied *before* formatting, so previewing a million-row table
  is instant. Set `CROWS:n` at the prompt to change it (e.g. `CROWS:10`); small tables print
  in full. Implemented in `amtab`/`amkeyed`/`amdict` (amber.k).
- **`examples/peach.k`**: a runnable Monte-Carlo demo that times serial `` f'y `` vs
  `peach[f;y]` so you can see the multi-core speedup on your own hardware
  (`AMBER_THREADS=8 ./amber examples/peach.k`).
- **Banner shows v1.6** and advertises bare qSQL + parallel `peach`.
- **`peach` is now really parallel (multi-core), in C.** `peach[f;y]` forks
  `AMBER_THREADS` worker processes (default 4), each applies `f` to a slice of `y`,
  serialises its result (`` `k ``) down a pipe, and the parent deserialises (`val`) and
  concatenates. Because `(. `k v) ~ v` holds for every value, the result is identical to
  serial `` f'y ``, verified across vectors, symbols, tables, nested and ragged results, and
  a 200-iteration stress run; all 226 tests still pass. Set `AMBER_THREADS=N` to control the
  worker count (`=1` forces serial). Implemented as a new C primitive (`peachC` in `i.c`,
  wired through the `sym1` system-function table), which is additive, so it can't affect the serial
  core. Fork-based (copy-on-write heap) so there are **no data races**: this matches how
  q gets multi-core and avoids the atomic-refcount tax that shared-memory threading would
  put on all single-threaded code. Unlike Python threads (GIL-bound), Amber's workers run on
  all cores at once. Best for coarse-grained, compute-heavy per-item work; see BENCHMARKS.md
  for when the fork/serialise overhead makes serial `'` the better choice.

## 1.5
- **The v1.5 extended modules now load in the REPL.** `repl.k` previously loaded only
  `amber.k` + `fin.k`, so `std`/`qsql`/`temporal`/`sys`/`hdb`/`ipc`, and therefore `sel`,
  `select … by …`, the moving aggregates and the temporal helpers, were silently unavailable at
  the prompt. `repl.k` now loads all six in dependency order.
- **Bare qSQL.** You can type `select … by … from … where …`, `exec`, `update`, and `delete`
  directly, with no `sel"…"` wrapper. A reader rewriter (`qrw` in `qsql.k`) turns such a line into
  the matching `sel/exq/upd/del "…"` call before evaluation; it also handles assignment
  (`r:select …`) and prefixes (`5#select …`, `count select …`), and leaves ordinary
  expressions and the explicit string forms untouched. Documented on the `\j` help page and in
  AMBER.md §7.
- **`select from t` fix.** `sel` now parses a column-less `select from t [where …]` (a leading
  `from`, all columns) correctly instead of mis-splitting the clause.
- **Benchmarks + sanity harness.** New `BENCHMARKS.md` and `bench/` (Amber vs numpy/pandas here;
  auto-runs growler/k, kdb+/q, DuckDB, Polars where installed, via `bench/run.sh`). All aggregation
  results cross-check exactly against numpy/pandas; Amber's `group-by` and `distinct` beat pandas.
- **Faster as-of join.** `aj`'s matcher (`ajm`) now issues **one vectorised `bin` per group**
  (`'` on a sorted noun) instead of a per-row scalar search, which is ~6× faster (≈700→115 ms at 50 k
  rows), identical results, all 226 tests still pass. (`wj` still uses the per-row form.)
- **`build.sh` defaults to portable `-O3 -flto`** (was `-O2`). Link-time optimisation is
  auto-detected with a safe fallback if the compiler lacks it; `filter` ~2× faster and the
  hash/group kernels ~20% faster, with no `-march` so the binary stays portable.
  `AMBER_NATIVE=1 ./a` opts into `-march=native -funroll-loops` (group-by roughly halves again).
  PGO was tested and dropped, because the gain was noisy and not worth the two-pass build. See
  BENCHMARKS.md.

## 1.4.1
- **`gentq` now marks both key columns**: `time` gets the `` `s`` sorted attribute and `sym`
  gets `` `p`` parted — both visible in `meta trades` / `meta quotes` (via `fin.k`'s
  `sortcol`/`partcol` helpers). `test-fin.k` asserts both (now 35 tests).
- **Help expanded**: the `\z` page documents all four attributes (`` `sa`` `` `ua`` `` `pa``
  `` `ga`` + `` `at``, with complexity), and a new **`\m` page** documents the whole `fin.k`
  HFT vocabulary. Added to the main `\` menu.

## 1.4
- **`fin.k`, a financial / HFT module** (auto-loaded after `amber.k`): a fixed `gentq[n]`
  that sets global `trades`/`quotes` tables with **numeric times** and attributes on the key
  columns (`` `s`` on `time`, `` `p`` on `sym`); an O(1) grouped index (`bysym`/`symrows`);
  order-book analytics (`mid` `spread`
  `spreadbps` `micro` `imbal`); trade analytics (`vwap` `twap` `tsign` `signedvol`
  `effspread` `notional`); returns/vol (`ret` `logret` `rvol` `movavg` `movsum` `movmax`
  `movmin` `ema` `rollstd`); `bars` (OHLCV) and `symstats`; and `pt` (time-formatted print).
- **All four attributes now exist in C**: `` `sa`` (sorted), `` `ua`` (unique),
  `` `pa`` (parted), `` `ga`` (grouped); `` `at`` reports `s`/`u`/`p`/`g`; `meta` shows them.
  Sorted **and parted** columns get O(log n) kernel find; grouped + the group index give O(1)
  per-symbol slicing (see `bench-fin.k`: ~20,000x vs a linear scan).
- **Join fix**: joins require **numeric** time columns, so store times as ms and format only for
  display (`tsym`/`pt`). `stime` on the stored column breaks `aj` (it makes time a string).
- New: `examples/hft.k` (full HFT walkthrough), `examples/attributes.k`,
  `examples/practice.k`, `test-fin.k` (32 tests), `bench-fin.k`. Core suite: 153 tests.


## 1.3
- **Fixed table/grid rendering** used by both `show` and the bare-expression REPL:
  `amdict` now handles list-valued dicts (e.g. `group`), `amcells` renders nested columns
  (e.g. `xgroup`), and `iskeyed` no longer crashes on plain vectors (it used odometer on
  non-dicts). `all`/`any` no longer rely on the unsupported `` `b$`` cast.
- **`./a` rebuilds when the C sources are newer than the binary**: no more running a stale
  build (this was why `([]…)` tables didn't render for some copies).
- **New banner** with a techy subtitle; **`examples/tour.k`** shows a worked, tested example of
  every function; test suite grown to **148 assertions** covering essentially the whole library.
- Rewrote the GitHub README.


## 1.2
- **`([]col:vals;…)` table literals** and **`([key:vals]col:vals)` keyed-table literals**,
  implemented in the C parser (`p.c`), so you build tables the q way, with no `+…!(…)` needed.
- **Own identity**: every reference to the upstream array core has been removed from the code,
  banner, help and docs; the language stands alone as Amber. (AGPLv3 attribution is retained in
  `NOTICE`, as the licence requires.)
- **New banner**: a clean wordmark, no clutter.
- **`bench.k`**: attribute speed harness (find/`in`, sorted vs unsorted, across sizes).
- **`MISSING.md`**: an honest map of q features not yet in Amber, with a roadmap.
- **`round[d;x]`**, table-literal tests; suite now 104 assertions.


## 1.1
- **Temporal / tick support**: `hms hh mm sec milli minute second stime ptime` (time-of-day
  as ms since midnight, mirroring q's `time.hh` / `time.minute` accessors), plus
  `minbar` / `bar` / `xbar` for tick.minute-style OHLC bucketing.
- **`meta` shows attributes**: now a keyed table with `c` (column), `t` (type) and
  `a` (attribute), so a sorted column shows `a: s`.
- **Grid rendering**: `show` / auto-print renders tables, keyed tables and dicts as clean
  q-style grids; `tsym[t;c]` formats time columns as `HH:MM:SS.mmm`.
- **Restructured help**: `\q` (scalars/agg/sets/strings), `\j` (tables/joins/qSQL),
  `\z` (temporal/attributes/display), plus a reorganised main `\` menu.
- **Examples**: `examples/basics.k` and `examples/tick.k` (realistic trades & quotes,
  as-of and window joins, VWAP, 1-minute OHLCV bars).
- **`round[d;x]`** helper.
- **CI**: GitHub Actions builds and runs the test suite (now 97 assertions) on every push.

## 1.0
- Amber: a low-latency array language with a q vocabulary. Aggregations, dictionaries, tables, keyed tables,
  joins (`lj ij uj pj ej aj aj0 wj asof`), qSQL (`qwhere qselect qby fby xgroup ungroup`),
  strings, and **C-level sorted attributes** that turn `?`/`in` into O(log n) binary search.
