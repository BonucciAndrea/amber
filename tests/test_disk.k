/ ============================================================================
/ tests/test_disk.k  -  the on-disk layer: column files, splayed and partitioned tables.
/ GNU AGPLv3 - see LICENSE and NOTICE.
/ ----------------------------------------------------------------------------
/ `wcol / `rcol (src/dsk.c) write and map one column file; hdb.k builds splayed tables, the sym file, set/get,
/ Q.dpft and loaddb on them, and qsql.k hands a partitioned table to hdb.k's qpsel. Everything is written under
/ a fresh directory in /tmp and removed at the end.
/ Run it from anywhere:  ./amber tests/test_disk.k
/ ============================================================================
DIR:{$[#p:"/"/-1_"/"\x;p;"."]}`argv 1
LOAD:{{. x^(`c$13)}'0:x;}
LOAD DIR,"/../amber.k"
LOAD DIR,"/../std.k"
LOAD DIR,"/../qsql.k"
LOAD DIR,"/../temporal.k"
LOAD DIR,"/../sys.k"
LOAD DIR,"/../hdb.k"
LOAD DIR,"/harness.k"
T:"/tmp/amber_disk_",$`t[]   / the microsecond clock: the seed is fixed, so a random name was the same in every run
rm:{`x(("/bin/rm";"-rf";x);"");}
rm T

/ ---- one column file: every kind back as it went in --------------------------
rt:{[tag;v]f:T,"/c/",$tag;`wcol(f;v;-1;0);r:`rcol f;t[tag;(v~r)&(@v)~@r;1b]}
rt[`colFloat;1000?1.0]
rt[`colLong;-500+1000?1000]
rt[`colBig;1000?2000000000]
rt[`colShort;1000?30000]
rt[`colByte;1000?100]
rt[`colBool;1000?2=1000?2]
rt[`colChar;"hello world"]
rt[`colEmpty;0#0.0]
/ an attribute byte (7) that names none of the four is 'format: it was copied in, and `at read "\0supg" past its end
x:`wcol(T,"/c/att";1 2 3;-1;0);AB:1:T,"/c/att"
ra:{(T,"/c/att2") 1:(7#AB),(`c$x),8_AB;.[{`at@`rcol x};,T,"/c/att2";{*"\n"\x}]}
t[`colAttrByte;ra'5 200 4;("format";"format";`g)]
rt[`colNested;(1 2;"ab";`x`y)]
rt[`colAtom;42]
rt[`colDict;`a`b!1 2]
rt[`colTable;([]a:1 2 3;b:`x`y`z)]
rt[`colSyms;`a`bb`cccccc]
rt[`colNulls;0N 1 0N]
rt[`colFloats;0n 1.5 -0w 0w -0.0]
rt[`colDates;2026.01.01 2026.01.02 2026.01.03]
/ 2.9.0: a temporal list is a flat column (kind 0, type 33 for dates); a column of date atoms an older Amber wrote (kind 3,
/ made here from a general list of them, as -9! of old bytes gives one) reads back as a typed list
rt[`colStampNulls;2026.01.15D09:30:00.000000000 0Np]
rt[`colMinutes;09:30 0N 09:31]
rt[`colMonths;2026.01 0N 2026.03m]
x:`wcol(T,"/c/dt";2026.01.01 2026.01.02;-1;0);t[`colDateFlat;(1:T,"/c/dt")5 6;0x0021]
g:`des@0x414d4201010002000000000000001a192500001a1a250000;x:`wcol(T,"/c/kt";g;-1;0)
t[`colOldTime;(@g;(1:T,"/c/kt")5 6;`rcol T,"/c/kt";@`rcol T,"/c/kt");(`A;0x031a;2026.01.01 2026.01.02;`D)]
v:asc 1000?1000;`wcol(T,"/c/s";v;-1;0);t[`colKeepsSorted;attr `rcol T,"/c/s";`s]
dom:`ibm`msft`aapl;sy:100?dom;x:`wcol(T,"/c/e";dom?sy;#dom;0)
t[`colEnum;`rcol(T,"/c/e";dom);sy]
t[`colEnumRaw;`rcol T,"/c/e";dom?sy]
te[`colEnumShort;"`rcol(T,\"/c/e\";2#dom)"]
big:1000000?1.0;`wcol(T,"/c/big";big;-1;0);r:`rcol T,"/c/big"
t[`colMapped;r;big]
r[0]:-1.0
t[`colWritePrivate;(`rcol T,"/c/big")0;big 0]
te[`colMissing;"`rcol T,\"/c/nope\""]
(T,"/c/junk") 1:"not a column file at all, just some text that is long enough"
te[`colNotOurs;"`rcol T,\"/c/junk\""]
/ a file that opens but is shorter than the header page is 'format, as other damage; 'io is a file that cannot be
/ opened or read, and a directory (#94 Q14)
x:`wcol(T,"/c/ff";1 2 3;-1;0);(T,"/c/gg") 1:4000#1:T,"/c/ff";(T,"/c/hh") 1:""
rc:{.[{`rcol x};,T,"/c/",x;{*"\n"\x}]}
t[`colShort;rc'("gg";"hh";"junk";"nope";"");("format";"format";"format";"io";"io")]
t[`fszMissing;`fsz T,"/c/nope";-1]
t[`fszDir;`fsz T,"/c";-2]
t[`ldir;(`ldir T)1;()]

/ ---- `csvr: what a cell holds -------------------------------------------------
/ #94 Q15: bytes after a closing quote stay in the cell (they ended the row: three rows of symbols here), and a NUL is
/ an ordinary byte (it ended the file: two rows); a symbol ends at it, as `$ ends one. `csvx: the reference reader agrees
x:mkd T,"/csv";CQ:{f:T,"/csv/",$x;f 1:y;f}
CQ1:CQ[`q1;"x,y\n\"a\"b,c\n1,2\n"];CQ2:CQ[`q2;"v,w\n1,\"a\"b\n2,\"c\"\n"];CQ3:CQ[`q3;"x,y\n1,2\n3,",(`c$0),"4\n5,6\n"]
CQ4:CQ[`q4;"x,y",(`c$0),"z\n1,2\n"]
t[`csvrQuoteTail;`csvr CQ1;+`x`y!(`$("a\"b";,"1");`$(,"c";,"2"))]
t[`csvrQuoteTailRow;`csvr CQ2;+`v`w!(1 2;`$("a\"b";,"c"))]
t[`csvrNul;`csvr CQ3;+`x`y!(1 3 5;`$(,"2";"";,"6"))]
t[`csvrNulHeader;`csvr CQ4;+`x`y!(,1;,2)]
t[`csvxQ15;`csvx'(CQ1;CQ2;CQ3;CQ4);1 1 1 1]
/ NULs at the end of the file are data too: in the last cell, that column is symbols (q's typed reader gives 0N);
/ a NUL line, at the end or inside, is a row whose first cell is no number (q's typed reader gives a row of nulls)
Z0:`c$0
CQ8:CQ[`q8;"a,b\n1,2\n3,4",3#Z0];CQ9:CQ[`q9;"a,b\n1,2\n3,4\n",3#Z0];CQ10:CQ[`q10;"a,b\n1,2\n",Z0,"\n3,4\n"]
t[`csvrNulEnd;`csvr'(CQ8;CQ9;CQ10);(+`a`b!(1 3;`$(,"2";,"4"));+`a`b!(`$(,"1";,"3";"");2 4 0N);+`a`b!(`$(,"1";"";,"3");2 0N 4))]
/ a whole number past 64 bits is no long: it read as 0W (or 0N) in a long column, and now its column is floats, as
/ strtod reads it (q's typed reader, told "J", gives 0N); the 64-bit ends stay longs
CQ5:CQ[`q5;"v\n12345678901234567890\n7\n"];CQ6:CQ[`q6;"v\n-9223372036854775809\n1\n"]
t[`csvrBigInt;(`csvr CQ5;`csvr CQ6);(+(,`v)!,1.2345678901234567e19 7.0;+(,`v)!,-9.223372036854776e18 1.0)]
t[`csvrInt64Ends;`csvr CQ[`q7;"v\n9223372036854775807\n-9223372036854775807\n"];+(,`v)!,9223372036854775807 -9223372036854775807]

/ ---- .csv.read (2.9.2): KDB-X's csv module, every column typed from its text -----
/ every row is looked at, so a value past the sample never turns into a null (csvReadEveryRow)
CX1:CQ[`r1;"s,p,z,d,t,b,c\nAAPL,1.5,10,2026-01-02,10:00:01,true,x\nMSFT,2,,2026-01-03,10:00:02,no,y\n"];CR1:.csv.read CX1
t[`csvReadInfer;(.csv.infer CX1)`qtype;"*FJDVBC"]
t[`csvReadVals;(CR1`p;CR1`z;CR1`d;CR1`t;CR1`b;CR1`c;CR1`s);(1.5 2.0;10 0N;2026.01.02 2026.01.03;10:00:01 10:00:02;10b;"xy";("AAPL";"MSFT"))]
t[`csvReadPsv;.csv.read CQ[`r2.psv;"a|b\n1|x\n2|y\n"];+`a`b!(1 2;"xy")]
t[`csvReadDelim;.csv.read[CQ[`r3;"a;b\n1;2\n3;4\n"];";"];+`a`b!(1 3;2 4)]
t[`csvReadTsv;.csv.read CQ[`r4.tsv;"a",(`c$9),"b\n5",(`c$9),"6\n"];+`a`b!(,5;,6)]
CX5:CQ[`r5;"a,b,c\n1,40000,5\n2,3,\n"]
t[`csvReadFrugal;.csv.infer[CX5;([frugal:1b])]`qtype;"HIJ"]
t[`csvReadNoFrugal;(.csv.infer CX5)`qtype;"JJJ"]
CX6:CQ[`r6;"a,b\n1,N/A\n2,7\n"]
t[`csvReadNulls;(.csv.read CX6)`b;0N 7]
t[`csvReadNullsOpt;(.csv.read[CX6;([nulls:,"7"])])`b;("N/A";,"7")]
t[`csvReadTypeF;(.csv.read[CX1;([types:`z`s!"FS"])])`z;10 0n]
t[`csvReadTypeS;(.csv.read[CX1;([types:`z`s!"FS"])])`s;`AAPL`MSFT]
t[`csvReadSkip;cols .csv.read[CX1;([types:`p`d!"  "])];`s`z`t`b`c]
t[`csvReadCols;cols .csv.read[CX1;([columns:`d`s])];`s`d]
t[`csvReadNrows;#.csv.read[CX1;([nrows:1])];1]
t[`csvReadNoHeader;.csv.read[CQ[`r7;"1,x\n2,y\n"];([header:0b])];+`col1`col2!(1 2;"xy")]
t[`csvReadMdy;(.csv.read[CQ[`r8;"d\n01/02/2026\n12/31/2025\n"];([dateOrder:`mdy])])`d;2026.01.02 2025.12.31]
t[`csvReadIso;(.csv.read CQ[`r9;"p\n2026-01-02T10:00:00.5Z\n2026-01-02 11:00\n2026-01-02D12:00:00.000000001\n"])`p;2026.01.02D10:00:00.500000000 2026.01.02D11:00:00.000000000 2026.01.02D12:00:00.000000001]
t[`csvReadSym;(.csv.infer CQ[`r10;"s\n",("\n"/40#("AA";"BB")),"\n"])`qtype;,"S"]
CX11:CQ[`r11;"a,b\n1,\n2,\n"]
t[`csvReadDiscard;cols .csv.read[CX11;([discardEmpty:1b])];,`a]
t[`csvReadEmptyCol;(.csv.read CX11)`b;"  "]
t[`csvReadNoCols;#.csv.read[CQ[`r12;"a,b\n"];([discardEmpty:1b])];0]
t[`csvReadEveryRow;last(.csv.read CQ[`r13;"d\n",("\n"/6000#,"2026-01-02"),"\nlater\n"])`d;`later]
t[`csvReadBadOpt;.[.csv.read;(CX1;([frugl:1b]));{`bad}];`bad]
t[`csvReadQuoted;(.csv.read CQ[`r14;"a,b\n\"x,1\",\"say \"\"hi\"\"\"\n\"y\",z\n"])`b;("say \"hi\"";,"z")]
/ what came with it: q's date forms in "D"$ and "P"$, '[f;enlist] taking 1 to 8 arguments, .ns.name for any namespace, ([k:v])
t[`castDateForms;"D"$("2026-01-02";"2026/01/03";"20260104");2026.01.02 2026.01.03 2026.01.04]
t[`castStampIso;"P"$"2026-01-02T10:00:00.5Z";2026.01.02D10:00:00.500000000]
t[`composeEnlist;(('[{x};enlist])[1;2];('[{x};enlist])[1]);(1 2;,1)]
nsq.v:7
t[`dotNamespace;.nsq.v;7]
t[`dictLiteral;([a:1;b:2]);`a`b!1 2]

/ ---- values, splayed tables, the sym file ------------------------------------
dt:([]sym:`a`b`c`a;px:1 2 3 4.0;n:10 20 30 40;s:("ab";"c";"";"def"))
t[`dsetDget;dget dset[T,"/one";dt];dt]
x:splay[T,"/db/t";dt]
t[`splayDload;dload T,"/db/t";dt]
t[`symFile;dget T,"/db/sym";`a`b`c]
x:splay[T,"/db/t2";([]sym:`d`a`e;v:1 2 3)]
t[`symGrows;dget T,"/db/sym";`a`b`c`d`e]
t[`oldStillReads;dload T,"/db/t";dt]
/ a set that fails partway leaves the old table and the sym file: every file is written before any is renamed
/ (#94 Q12). A directory where the sym file's temporary file goes makes its write fail. Since 2.9.1 the table's own
/ files go to a stage next to it (src/dsk.c), so the failure can't be put among them; none of the stage is left
h:`$":",T,"/db/f/";x:h set ([]a:1 2;s:`x`y);x:mkd T,"/db/sym.tmp";z:dget T,"/db/sym"
x:.[set;(h;([]a:!5;s:5#`zp`zq));{*"\n"\x}]
t[`splayFailOld;(x;.[get;,h;{*"\n"\x}];z~dget T,"/db/sym";`ldir T,"/db/f";#{x@&{"."=*x}'x}@*`ldir T,"/db");("io";([]a:1 2;s:`x`y);1;(();(".d";,"a";,"s"));0)]
x:`x(("/bin/rmdir";T,"/db/sym.tmp");"")
wa:{x:`wcol((T,"/c/w1";1 2;-1;0);(T,"/c/w2";`k;-1;0));(x;`rcol T,"/c/w1";`rcol T,"/c/w2")}
tv[`wcolAll;"wa[]";((T,"/c/w1";T,"/c/w2");1 2;`k)]   / a list of quadruples: all written, then renamed
wd:{x:.[{`wcol((T,"/c/w3";1 2;-1;0);(T,"/c/w3";3 4;-1;0))};,0;{*"\n"\x}];(x;`fsz T,"/c/w3";`fsz T,"/c/w3.tmp")}
tv[`wcolDup;"wd[]";("domain";-1;-1)]   / a path named twice: nothing is written
/ set of a keyed table to a splay is 'type, as q's set (it wrote the unkeyed table), and so is Q.dpft of one (q: 'nyi); nothing
/ is written. One file keeps a keyed table whole
kt:([k:1 2]v:3 4)
t[`splayKeyed;(.[set;(`$":",T,"/db/k/";kt);{*"\n"\x}];`fsz T,"/db/k";.[Q.dpft;(T,"/hdbk";2026.01.01;`v;`kt);{*"\n"\x}];`fsz T,"/hdbk");("type";-1;"type";-1)]
x:splay[T,"/db/k2";kt]
t[`setKeyedFile;(get(`$":",T,"/kf") set kt;dload T,"/db/k2");(kt;([]k:1 2;v:3 4))]   / Amber's splay still writes it unkeyed
x:mkd T,"/old";(T,"/old/x") 1:`k 1 2 3
t[`oldTextFile;dget T,"/old/x";1 2 3]
h:`$":",T,"/db/u/"
x:h set dt
t[`setSplays;get`$":",T,"/db/u";dt]
x:(`$":",T,"/f") set 1 2 3
t[`setFile;get`$":",T,"/f";1 2 3]
x:(`$":",T,"/fb") set 1010B
t[`setBitsGroup;.[{(`ser@x;=x)};,get`$":",T,"/fb";{x}];(`ser@1010B;=1 0 1 0)]   / a bit mask comes back one, and = takes it (#94 Q6)
x:`zzdisk set 7
t[`setGlobal;get`zzdisk;7]
/ get reads only the binary format: a text file or table is 'format and never run (#94 Q11). dget and dload still
/ read the files Amber wrote before 2.7, by running them
x:mkd T,"/old/tt";(T,"/old/tt/.d") 1:`k@,`a;(T,"/old/tt/a") 1:"zzrun:1;5 6";(T,"/old/run") 1:"zzrun:42;1+2"
ge:{.[get;,`$":",T,x;{*"\n"\x}]}
t[`getText;(ge"/old/run";ge"/old/tt";ge"/old/nope";.[.:;,`zzrun;{"unset"}]);("format";"format";"io";"unset")]
x:dget T,"/old/run";y:dload T,"/old/tt"
t[`getTextDget;(x;y);(3;+(,`a)!,5 6)]

/ ---- 0: and 1: of a path ---------------------------------------------------------
ER:{[f;a].[f;a;{*"\n"\x}]};N0:`c$0;x:mkd T,"/io";P0:T,"/io/ab";P0 1:"kept"
/ #94 Q16: a path holding a NUL is 'domain (open() took the name before it: "ab\0cd" 1: y wrote ab)
t[`pathNul;(1:P0;ER[{1:x};,P0,N0,"zz"];ER[{0:x};,P0,N0];ER[{x 1:"nul"};,P0,N0,"cd"]);("kept";"domain";"domain";"domain")]   / items run from the right
t[`pathNulVerbs;(1:P0;ER[{`csvr x};,P0,N0];ER[{`fsz x};,P0,N0];ER[{`ldir x};,T,N0];ER[{`rcol x};,P0,N0];ER[{`wcol(x;1 2;-1;0)};,P0,N0,"cd"];ER[{`x(x;"")};,("/bin/echo";"a",N0)]);(,"kept"),6#,"domain"]
/ . of a string reads it as a C string, so \l and \cd (and a shell command) of a path holding a NUL took the name before it
/ (that line is refused before it runs, as the lines before it run; a \ that starts a line inside a string is no command,
/ and code holding a NUL is cut there, as before)
LD:0;(T,"/io/ld.k")0:,"LD:1"
t[`pathNulText;(LD;ER[.:;,"\\l ",T,"/io/ld.k",N0,"zz"];ER[.:;,"LD:2\n\\l ",T,"/io/ld.k",N0];ER[.:;,"\\cd ",T,N0];ER[.:;,"\"a\n\\tb\"",N0]);(2;"domain";"domain";"domain";"a\n\tb")]
/ a script's \l and \cd lines and a line on stdin reach the parser the same way: the script stops with 'domain at that line
SA:0;LD:0;(T,"/io/s1.k")0:("SA:1";"\\l ",T,"/io/ld.k",N0,"zz");(T,"/io/s2.k")0:("SA:2";"\\cd ",T,N0,"zz")
t[`pathNulScript;(SA;LD;ER[.:;,"\\l ",T,"/io/s1.k"];ER[.:;,"\\l ",T,"/io/s2.k"]);(1;0;"";"")]   / a script's error is printed where it stops, so the trap sees ""
t[`pathNulStdin;`x(("/bin/sh";"-c";"exec \"$0\" 2>/dev/null";`argv 0);"LD:0\n\\l ",T,"/io/ld.k",N0,"zz\nLD\n");"0\n"]
/ x 0: y and x 1: y whose path does not open ('domain for a NUL, 'io for a missing directory) free y: \m reported it
/ (in a process of its own, as \m reports the running script's own text)
t[`pathNulFree;`x(("/bin/sh";"-c";"exec \"$0\"";`argv 0);"y:\"abc\";z:(\"ab\";\"cd\");.[{\"ab\\000cd\" 1: x};,y;{x}];.[{\"ab\\000cd\" 0: x};,z;{x}];.[{\"/nonexistent/dir/f\" 1: x};,y;{x}];.[{\"/nonexistent/dir/f\" 0: x};,z;{x}];\n\\m\n");""]
/ q's file handles: `:path names the file path to 0: and 1:, as to set and get (taken for host:port, it was 'domain)
FH:`$":",T,"/io/fh";x:ER[{FH 0:x};,("ab";,"c")]
t[`fileHandleRead;(ER[{0:x};,T,"/io/fh"];ER[{0:x};,FH];ER[{1:x};,FH];ER[{1:x};,(FH;1 2)]);(("ab";,"c");("ab";,"c");"ab\nc\n";"b\n")]
x:ER[{FH 1:x};,"xy"]
t[`fileHandleWrite;ER[{1:x};,T,"/io/fh"];"xy"]
/ a FIFO is read to its end: a short read from a pipe means "not written yet", where 0:, 1: and \l stopped (a writer
/ that paused was read in part); a socket still returns what one read gives
FF:{[p;a;b]x:`x(("/usr/bin/mkfifo";p);"");x:`x(("/bin/sh";"-c";"((printf '",a,"'; sleep 0.3; printf '",b,"') >",p,") </dev/null >/dev/null 2>&1 &");"");p}
t[`fifoRead;(ER[{0:x};,FF[T,"/io/p1";"one\\n";"two\\n"]];ER[{1:x};,FF[T,"/io/p2";"one\\n";"two\\n"]]);(("one";"two");"one\ntwo\n")]
FA:FB:0;x:ER[.:;,"\\l ",FF[T,"/io/p3";"FA:1\\n";"FB:2\\n"]]
t[`fifoLoad;FA,FB;1 2]
/ #94 Q17: a regular file whose size the kernel does not report (Linux's /proc: size 0, or lseek refuses it) is read as
/ a stream ('io or "" before). Only where /proc is; an empty file still reads as "", and a negative offset is 'io
PX:.[{"Linux"~5#1:x};,"/proc/version";{0b}];PV:(1b;"Linux";,"Linux";"version")
t[`procRead;$[PX;(ER[{0<#1:x};,"/proc/self/status"];ER[{5#1:x};,"/proc/version"];ER[{0:x};,"/proc/sys/kernel/ostype"];ER[{1:x};,("/proc/version";6 7)]);PV];PV]
E0:T,"/io/empty";E0 1:""
t[`readEmpty;(1:E0;0:E0;1:(E0;5 3);ER[{1:x};,(E0;-1 3)]);("";();"";"io")]
/ 1:(path;i n) and 0:(path;i n) free the (i;n) pair: \m reported it on every call (in a process of its own)
t[`readRangeFree;`x(("/bin/sh";"-c";"exec \"$0\"";`argv 0);"x:1:(\"",P0,"\";0 2);x:0:(\"",P0,"\";1 2);x:1:(\"",P0,"\";i:1 2);\n\\m\n");""]

/ ---- a partitioned database ------------------------------------------------
trade:([]sym:`ibm`msft`ibm`aapl;px:10 20 11 30.0;sz:100 200 300 400)
x:{[d]Q.dpft[T,"/hdb";d;`sym;`trade]}'2026.01.02 2026.01.03 2026.01.05
t[`loaddb;loaddb T,"/hdb";,`trade]
t[`ptCols;cols sel"select from trade";`date`sym`px`sz]
t[`ptRows;#sel"select from trade";12]
t[`ptPrune;#sel"select from trade where date=2026.01.03";4]
t[`ptPruneWithin;#sel"select from trade where date within 2026.01.02 2026.01.03";8]
t[`ptByDate;(+value sel"select sum sz by date from trade")`sz;1000 1000 1000]
t[`ptByDateSym;(+value sel"select sum sz by date,sym from trade where date>2026.01.02")`sz;400 400 200 400 400 200]
t[`ptBySym;(+value sel"select sum sz by sym from trade where date within 2026.01.02 2026.01.03")`sz;800 800 400]
t[`ptExec;exq"exec px from trade where date=2026.01.05,sym=`ibm";10 11.0]
te[`ptUpdate;"upd\"update px:0 from trade\""]
te[`ptDelete;"del\"delete from trade where px>0\""]
t[`ptab;#ptab[`trade;()];12]
t[`ptabSome;#ptab[`trade;,2026.01.03];4]
t[`ptSortedSym;attr (sel"select from trade where date=2026.01.02")`sym;`p]
trade2:([]px:1.5 2.5;sym:`z`y;sz:1 2);x:Q.dpft[T,"/hdb2";2026.01.03;`sym;`trade2]
t[`dpftOrder;(`rcol T,"/hdb2/2026.01.03/trade2/.d";`rcol T,"/hdb2/2026.01.03/trade2/px");(`sym`px`sz;2.5 1.5)]   / the parted column first, as q's .Q.dpft
x:loaddb T,"/hdb"
t[`reload;#sel"select from trade";12]
/ 2.9.1: a splayed table next to the partitions loads too (hdb.pok took any name under 10 characters for a partition)
x:splay[T,"/hdb/ref";([]sym:`ibm`aapl;sector:`tech`tech)]
t[`loaddbRef;asc loaddb T,"/hdb";`ref`trade]
t[`pokShort;hdb.pok'("ref";"2026.01.02";"12";"2026.1.2");0 1 1 0]
/ 2.9.1: a table rewritten whole is swapped in by two renames; one a crash cut between them is finished on loading
x:splay[T,"/hdb/sw";([]a:1 2)]
x:splay[T,"/hdb/.sw.amber-tmp";([]a:3 4)]
x:`x(("/bin/mv";T,"/hdb/sw";T,"/hdb/.sw.amber-old");"")
x:loaddb T,"/hdb"
t[`swapFinished;((dload T,"/hdb/sw")`a;#{x@&{"."=*x}'x}@,/`ldir T,"/hdb");(3 4;0)]

/ ---- \l of a script that loads itself ---------------------------------------
/ each level nested the loader on the C stack with no limit and crashed (SIGSEGV); now 'stack after 512 levels, as q's
/ 'stack after 500. Run in a process of its own, so a crash cannot stop the suite: the child prints the trapped error
/ (printed already, so "") and how many levels ran (511 under the script's own load)
x:mkd T,"/l";(T,"/l/rec.k") 0:("n+:1";"\\l ",T,"/l/rec.k")
(T,"/l/top.k") 0:("n:0";"r:.[.:;,\"\\\\l ",T,"/l/rec.k\";{x}]";"`0:(`k r),\"/\",$n")
t[`loadSelf;`x((`argv[]0;T,"/l/top.k");"");"\"\"/511\n"]
(T,"/l/cnd.k") 0:("m+:1";"$[m<300;. \"\\\\l ",T,"/l/cnd.k\";]")
m:0;x:.[.:;,"\\l ",T,"/l/cnd.k";{x}]
t[`loadNested300;m;300]   / a load that stops is not limited before 512

/ ---- 1: past 32 bits: file sizes and offsets are 64-bit ----------------------
/ they were cut to 32 bits: an offset of 2^32+k read at k, a negative one a page below 2^32 mapped far past the end
/ (SIGBUS on Linux, so in a process of its own), and a file of 2 to 4 GiB read as ""
x:mkd T,"/big";F1:T,"/big/ff";F1 1:"hello world"
rd:{.[{1:x};,x;{*"\n"\x}]}
t[`readOffset4G;rd(F1;4294967297 3);""]   / past the end, as 1:(F1;20 3); it was "ell"
t[`readOffsetNeg;rd'((F1;-1 3);(F1;-9223372036854775807 1));("io";"io")]   / the second was ,"e"
t[`readOffsetNegPage;`x(,`argv[]0;"`0:.[{1:x};,(\"",F1,"\";-4096 3);{*\"\\n\"\\x}]\n");"io\n"]
/ big files, sparse: only where the file system keeps them so (a 64 MiB probe takes no blocks), or they would be written
dd:{[f;n;s]`x(("/bin/dd";"of=",f;"bs=1";"seek=",$n;$[#s;"conv=notrunc";"count=0"]);s);f}
SP:64>. *"\t"\`x(("/usr/bin/du";"-sk";dd[T,"/big/probe";67108864;""]);"")
S2:$[SP;dd[T,"/big/s2g";2147483648;""];""];S4:$[SP;dd[dd[T,"/big/s4g";4294967301;""];4294967296;"XY"];""]
t[`readSize2G;$[SP;#1:S2;2147483648];2147483648]   / it was 0
t[`readSize4G;$[SP;rd S4;"limit"];"limit"]   / a vector's count is 32 bits; it was 5
t[`readOffset4GBig;$[SP;rd(S4;4294967296 2);"XY"];"XY"]   / it read at 0
rm T,"/big"

/ ---- x 1: y over the file y was read from: written from its start, not truncated first (Linux: y's pages, a map of
/ the file, were zeros by the time they were copied, and the file was all NULs; "bb" 1: get`:bb was SIGBUS) ----
/ WSL 1 is a Windows kernel: it will not cut or rewrite a file while a map of it is open, so these writes are 'io there
/ (the file stays as it was); they run where the kernel is Linux. Trapped, so a refusal fails a test, not the suite
LK:~like[.[{`x(("/usr/bin/uname";"-r");"")};,0;{""}];"*Microsoft*"];wo:{[f;y]$[LK;.[{x 1:y};(f;y);{0}];0];}
W:T,"/w";W 1:"original";wo[W;1:W]
t[`writeOwnRead;1:W;"original"]
v:1:W;wo[W;v]
t[`writeOwnReadKept;(v;1:W);2#,"original"]
B:T,"/bb";(`$":",B)set 5000#"abc";$[LK;wo[B;get`$":",B];B 1:5000#"abc"]
t[`writeOwnGet;1:B;5000#"abc"]

/ ---- 1: of less than 64 KB is a copy, not a map: a live read takes no slot of the 1024-map table (a thousand were
/ 'MMAP and an exit), and keeps its value when the file is written again (Linux showed the new bytes, and a shorter
/ file was SIGBUS, so in a process of its own) ----
M:T,"/m";M 1:5000#"x";v:1:M;M 1:5000#"y"
t[`readSmallKept;3#v;"xxx"]
sub:{`x(,`argv[]0;"M:\"",M,"\";",x,"\n")}
t[`readSmallCut;sub"M 1:5000#\"x\";v:1:M;M 1:\"zz\";`0:$v~5000#\"x\"";"1\n"]
t[`readSmallMany;sub"M 1:100#\"x\";v:{1:M}'!1100;`0:$(#v;+/#'v)";"1100\n110000\n"]
M 1:65535#"ab";v:1:M;M 1:65536#"cd"
t[`readSmallEdge;(v;1:M;1:(M;65530 10);1:(M;4096 3));(65535#"ab";65536#"cd";"cdcdcd";"cdc")]
/ a big read still maps, and the table (1024, the heap's regions among them) still fills: then 1: is 'MMAP, which a
/ trap catches (it ended the process), and the maps come back when the reads are freed; `rcol (get) reads the file
/ instead of mapping it
/ Cygwin never maps a file (1: reads it into a vector), so its map table never fills
CY:like[.[{`x(("/usr/bin/uname";"-s");"")};,0;{""}];"CYGWIN*"]
t[`readMapsFull;$[CY;"MMAP\n1000\n";sub"M 1:70000#\"x\";`0:*\"\\n\"\\.[{{1:M}'!x};,1100;::];v:{1:M}'!1000;`0:$#v"];"MMAP\n1000\n"]
G:T,"/g";x:`wcol(G;1 2 3 300;-1;0)
t[`rcolMapsFull;sub"v:{1:M}'!1000;G:\"",G,"\";w:{`rcol G}'!1100;`0:$(#w;+/w 1099;1 2 3 300~w 0)";"1100\n306\n1\n"]

/ 2.9.0: a database kdb+ wrote (tests/qdb: q's .Q.dpft, two date partitions of a table qt with one column of each type)
QD:DIR,"/qdb"
qs:`rcol QD,"/sym"
qc:{`rcol(QD,"/2026.01.02/qt/",x;qs)}
t[`qSymFile;qs;`ibm`msft]
t[`qDotD;`rcol QD,"/2026.01.02/qt/.d";`sym`px`n`l`d`p`sp`b`c`h`e`tm`mn`sc`mo`g]
t[`qColumns;qc'("sym";"px";"n";"l";"d";"p";"sp";"b";"c";"h";"e";"tm";"mn";"sc";"mo";"g");(`ibm`ibm`msft;1.5 3.5 0n;1 3 0N;10 0N 20;2026.01.01 2026.01.03 0Nd;2026.01.01D09:30:00.000000001 2026.01.01D10:00:00.000000000 0Np;0D01:00:00.000000000 0D00:00:01.000000000 0Nn;110b;"xzy";1 3 0N;1.5 3.5 2.5;09:30:00.000 10:00:00.001 0Nt;09:30 10:00 0Nu;09:30:15 10:00:00 0Nv;2026.01 2026.03 0Nm;1 16 255)]
t[`qSymAttr;`at qc"sym";`p]
loaddb QD
t[`qLoad;(in[`qt;tables[]];count qt;cols qt);(1b;6;`date,`rcol QD,"/2026.01.02/qt/.d")]
t[`qSelect;sel"select n:count i, s:sum l by sym from qt";([sym:`ibm`msft] n:4 2;s:20 40)]
/ and one with no .d (a repo that left the dot files out): its columns are its files
`x(("/bin/cp";"-r";QD;T,"/qnd");"")
{`x(("/bin/rm";"-f";T,"/qnd/",x,"/qt/.d");"")}'("2026.01.02";"2026.01.03")
loaddb T,"/qnd"
t[`qNoDotD;(count qt;asc cols qt;sel"select sum l from qt where date=2026.01.03");(6;asc`date,`rcol QD,"/2026.01.02/qt/.d";([]l:,30))]
/ 2.9.1: q 4's nested columns (tests/qnest: a splayed table q wrote, its items short and long, atoms and () among them)
QN:DIR,"/qnest/v/"
qn:{`rcol QN,x}
t[`qNestStr;qn"s";(127#"a";128#"b";"";,"e";"x";"hello")]
t[`qNestFloat;qn"f";(1.5;2.5 3.5;0#0n;200#1.0;0n;1 2.0)]
t[`qNestBool;qn"b";(101b;0b;();1b;10b;0101b)]
t[`qNestTs;qn"p";(2#2026.01.01D10:00:00.000000000;,2026.01.02D00:00:00.000000000;0#0Np;0#0Np;0Np,2026.01.01D00:00:00.000000000;,0Np)]
t[`qNestInt;qn"i";(1 2;0N 3;!0;,7;0N;5 6 7)]
t[`qNestTable;{v:get`$":",-1_QN;(count v;cols v;v[`s]5;v[`a]@&2<#'v`s)}[];(6;`a`s`f`b`p`i;"hello";0 1 5)]
/ 2.9.1: `:db/t/ upsert t adds the rows to the end of each column file (src/dsk.c `acl), the new symbols to db/sym first
A:T,"/ap";ah:`$":",A,"/ta/"   / not t: loaddb A below defines a global per table, and t is the harness
x:ah set ([]sym:`a`b;px:1 2.0;sz:10 20;tm:09:30:00.000 09:31:00.000)
x:ah upsert ([]sym:`c`a;px:3 4.0;sz:30 40;tm:09:32:00.000 09:33:00.000)
t[`appendRows;get ah;([]sym:`a`b`c`a;px:1 2 3 4.0;sz:10 20 30 40;tm:09:30:00.000 09:31:00.000 09:32:00.000 09:33:00.000)]
t[`appendSyms;`rcol A,"/sym";`a`b`c]
x:ah upsert ([]sym:,`d;px:,5.0;sz:,1000000;tm:,11:00:00.000)   / wider than the column's ints: the table is rewritten wider
t[`appendWiden;((get ah)`sz;`fsz A,"/ta/.amber-append");(10 20 30 40 1000000;-1)]
te[`appendMismatch;"ah upsert ([]sym:,`z;px:,1.0)"]
x:(`$":",A,"/n/") set ([]a:1 2;s:("ab";"cd"))
x:(`$":",A,"/n/") upsert ([]a:,3;s:,"ef")                      / a nested column can't grow in place: rewritten
t[`appendSer;get`$":",A,"/n";([]a:1 2 3;s:("ab";"cd";"ef"))]
x:(`$":",A,"/new/") upsert ([]a:1 2)
t[`appendNew;get`$":",A,"/new";([]a:1 2)]
tr:([]sym:`ibm`msft`ibm;px:1 2 3.0;sz:1 2 3)
x:Q.dpft[A;2026.01.01;`sym;`tr]
x:(`$":",A,"/2026.01.01/tr/") upsert ([]sym:,`zz;px:,9.0;sz:,9)
x:loaddb A
t[`appendPartition;((-1#ptab[`tr;,2026.01.01])`sym;-1#`rcol A,"/sym";`fsz A,"/2026.01.01/sym");(,`zz;,`zz;-1)]
/ into a database kdb+ wrote: q's own files grow. Its sym column has `p, kept after the items, so the first append
/ rewrites that partition; the second goes in place. q reads both back (sessions/2026-10-16-append)
x:`x(("/bin/cp";"-r";QD;T,"/qa");"")
x:loaddb T,"/qa"
qr:{[s]r:1#ptab[`qt;,2026.01.02];c:(cols r)except`date;@[+c!(+r)c;`sym;:;,s]}
x:(`$":",T,"/qa/2026.01.02/qt/") upsert qr`zz
x:(`$":",T,"/qa/2026.01.02/qt/") upsert qr`yy
x:loaddb T,"/qa"
t[`appendQ;(count qt;(ptab[`qt;,2026.01.02])`sym;-2#`rcol T,"/qa/sym");(8;`ibm`ibm`msft`zz`yy;`zz`yy)]
/ Amber's narrow ints are signed and have no null: an empty column then 1..200 kept 128 as -128, and 0N went in as
/ -2147483648. Both rewrite the table wider now
eh:`$":",A,"/te/";x:eh set ([]a:`long$());i:1;do[200;x:eh upsert ([]a:1000#i);i+:1]
t[`appendSigned;(get eh)`a;,/1000#'1+!200]
x:(`$":",A,"/tn/") set ([]a:1000#40000);x:(`$":",A,"/tn/") upsert ([]a:5 0N)
t[`appendNull;-3#(get`$":",A,"/tn")`a;40000 5 0N]
rm T
hexpect[160]
hreport"AMBER ON-DISK"
$[FAILN;`exit 1;]
