/ ============================================================================
/ hdb.k  -  on-disk data for Amber.  Loaded after sys.k.
/   dset / dget          a value <-> one file
/   splay / dload        a table <-> a splayed directory, one file per column plus a .d
/   set / get            the q names for both: `:db/t/ set t splays, `:f set x writes one file
/   Q.en / Q.dpft        enumerate a table's symbols, save one partition of a database
/   loaddb               map a whole database: partitioned tables, splayed tables, files
/   ptab                 a partitioned table (or some of its partitions) as one table
/   partsave / partload / parts   the older value-partitioned layout
/ Since 2.7 the files are binary. `wcol writes a column and `rcol maps it back (src/dsk.c), so a numeric
/ column costs one mmap to load and its pages come in as a query reads them. Symbol columns are kept as
/ indexes into the database's sym file, like q. Files written before 2.7 (Amber text) still read through dget and
/ dload, which evaluate them; get reads only the binary format.
/ ============================================================================

/ ---- paths ----------------------------------------------------------------
hdb.p:{[p]s:$[in[@p;`s`S];$p;p];$[(0<#s)&":"=*s;1_s;s]}         / a path from a string or a q handle `:db/t
hdb.sl:{[s]$[(1<#s)&"/"=*|s;-1_s;s]}                          / without a trailing /
hdb.par:{[p]i:&p="/";$[0=#i;".";0=*|i;"/";(*|i)#p]}           / the directory p is in
hdb.amc:{[f]$[0<`fsz f;[b:`c$4#1:f;("AMBC"~b)|/(2#b)~/:(`c$254 32;`c$253 32;`c$255 1)];0]}   / is f a binary Amber file, or one q wrote (2.9.0)
hdb.cols:{[dir]$[-1<`fsz dir,"/.d";`rcol dir,"/.d";`$f@&{~("."=*x)|("#"=*|x)|".tmp"~-4#x}'f:(`ldir dir)1]}   / a table's columns: its .d, else its files (2.9.0: a db q wrote can come without .d), never a .tmp a crash left
hdb.isd:{[dir](hdb.amc dir,"/.d")|-1=`fsz dir,"/.d"}          / a binary splayed table (a .d, or none)

/ ---- the sym file ---------------------------------------------------------
/ One per database, at db/sym. It only ever grows, so a column written against it stays readable.
/ HDBK and HDBV keep each one read so far with the size it had; a different size means read it again.
HDBK:0#`
HDBV:()
hdb.symf:{[db]db,"/sym"}
hdb.symc:{[db;z;s]k:`$db;$[in[k;HDBK];HDBV::@[HDBV;HDBK?k;:;,(z;s)];[HDBK::HDBK,k;HDBV::HDBV,,(z;s)]];s}
hdb.syml:{[db;f;z]hdb.symc[db;z;`rcol f]}
hdb.syms:{[db]f:hdb.symf db;z:`fsz f;k:`$db;$[z<0;0#`;~in[k;HDBK];hdb.syml[db;f;z];~z~*HDBV HDBK?k;hdb.syml[db;f;z];(HDBV HDBK?k)1]}
/ The indexes of v in db's syms (new names are added to the file first) and how many syms there are
hdb.isq:{[db]f:hdb.symf db;$[0<`fsz f;(`c$255 1)~2#`c$4#1:f;0]}   / is db a database kdb+ wrote (its sym file q's): then Amber writes q's files into it (2.9.0)
hdb.wr:{[db;w]$[hdb.isq db;`wcq w;`wcol w]}
/ hdb.lk[db;f] runs f[0] holding db's lock (src/dsk.c `dlk), from reading the sym file to writing it back, so two
/ processes adding symbols to one database can't lose each other's. An error in f lets go of it and goes on up
hdb.lk:{[db;f]h:`dlk db;r:@[{(1b;x 0)};f;{(0b;x)}];`duk h;$[r 0;r 1;`err r 1]}
hdb.enum:{[db;v]hdb.lk[db;hdb.enm0[db;v]]}
/ hdb.rc d settles what a write that died left in directory d (src/dsk.c `drc); hdb.rp p does it for a table p that
/ isn't there, under its directory's lock, before p is read
hdb.rc:{[d]$[-2=`fsz d;`drc d;0]}
hdb.rp:{[p]$[-1=`fsz p;[d:hdb.par p;$[-2=`fsz d;hdb.lk[hdb.dbof p;{[d;z]hdb.rc d}[d]];0]];hdb.isj p;hdb.lk[hdb.dbof p;{[p;z]`drc p}[p]];0]}
/ hdb.isj d: an append died in table d, its journal (or half of one) left (src/dsk.c `acl); hdb.rj d rolls it back,
/ the lock held already
hdb.isj:{[d](-1<`fsz d,"/.amber-append")|-1<`fsz d,"/.amber-append.tmp"}
hdb.rj:{[d]$[hdb.isj d;`drc d;0]}
hdb.enm0:{[db;v;z]d:hdb.syms db;u:?v;nw:u@&~in[u;d];$[#nw;[d:d,nw;hdb.wr[db;(hdb.symf db;d;-1;0)];hdb.symc[db;`fsz hdb.symf db;d]];0];(d?v;#d)}

/ ---- one value, one file -------------------------------------------------
dset:{[f;x]f:hdb.p f;`wcol(f;x;-1;0);f}
dget:{[f]f:hdb.p f;$[hdb.amc f;`rcol f;. `c$1:f]}

/ ---- splayed tables -------------------------------------------------------
/ splay["db/trades";t] writes db/trades/<col> for each column and db/trades/.d, symbols into db/sym. One `wcol writes
/ them all or none: each goes to its temporary file, synced, and they are renamed only once all are written, the sym
/ file first and .d last, so a set that fails leaves the old table (#94 Q12). A new table or partition is written under
/ a hidden name and renamed in whole, so a crash never leaves half of one (src/dsk.c). The symbol columns' new names are found
/ together, in the order they come, and the sym file grows by them once.
hdb.atc:{[v]a:$`at v;$[#a;1+"supg"?*a;0]}                      / attribute code kept in the column file
hdb.wq:{[f;s;n;v]$[`S~@v;(f;s?v;n;hdb.atc v);(f;v;-1;0)]}      / a column's (path;value;domain;attr) for `wcol
hdb.splay:{[dir;db;t]hdb.lk[db;hdb.spl0[dir;db;t]]}
hdb.spl0:{[dir;db;t;z]hdb.rc hdb.par dir;hdb.rc db;t:$[iskeyed t;unkey t;t];c:cols t;v:(+t)c;b:`S=@'v;s:$[|/b;hdb.syms db;0#`];nw:$[|/b;[u:?,/?'v@&b;u@&~in[u;s]];0#`];s:s,nw;w:{[dir;s;n;c;v]hdb.wq[dir,"/",$c;s;n;v]}[dir;s;#s]'[c;v];w:$[#nw;(,(hdb.symf db;s;-1;0)),w;w],,(dir,"/.d";c;-1;0);hdb.wr[db;w];$[#nw;hdb.symc[db;`fsz hdb.symf db;s];0];dir}
splay:{[dir;t]dir:hdb.sl hdb.p dir;hdb.splay[dir;hdb.dbof dir;t]}   / hdb.dbof, not hdb.par: splaying into a
/ partition (db/2026.01.03/trades) must enumerate against the DATABASE's sym, db/sym, which is what loaddb and ptab
/ resolve the column against. hdb.par gave the partition its own db/2026.01.03/sym, so the column came back as
/ whatever the root sym happened to hold at those indexes -- silently wrong symbols, no error. upsert already used
/ hdb.dbof, so an append and a write of the same table disagreed. Q.dpft passes the database in and never hit this.
hdb.dl:{[dir;s]c:hdb.cols dir;+c!{[dir;s;c]`rcol(dir,"/",$c;s)}[dir;s]'c}
hdb.old:{[dir]cs:. `c$1:dir,"/.d";+cs!{[dir;c]. `c$1:dir,"/",$c}[dir]'cs}   / a pre-2.7 text table
dload:{[dir]dir:hdb.sl hdb.p dir;hdb.rp dir;$[hdb.isd dir;hdb.dl[dir;hdb.syms hdb.dbof dir];hdb.old dir]}
/ dcols[dir;cs] reads only the columns cs. A splayed table's columns are separate files, so the ones left out cost
/ nothing: a flat column is mmapped (its pages come in as a query reads them) and a symbol column is the only one
/ that is resolved against the sym file, so skipping it skips that whole pass. On a wide table this is the
/ difference between touching one column and touching all of them.
hdb.dlc:{[dir;s;cs]+cs!{[dir;s;c]`rcol(dir,"/",$c;s)}[dir;s]'cs}
dcols:{[dir;cs]dir:hdb.sl hdb.p dir;hdb.rp dir;cs:$[`s~@cs;,cs;cs];$[hdb.isd dir;[c:hdb.cols dir;$[&/in[cs;c];hdb.dlc[dir;hdb.syms hdb.dbof dir;cs];`err"mismatch"]];cs#hdb.old dir]}

/ `:db/t/ upsert t (2.9.1): the rows go on the end of each column file (src/dsk.c `acl), the new symbols into the sym
/ file first, all under the database's lock, and a crash leaves the table as it was. A table not there yet is written
/ whole. A column `acl can't add to in place ('nyi: a `ser column) means the table is rewritten, old rows and new.
/ The columns must be the table's ('mismatch), and a keyed table is 'type, as q's
hdb.bn:{[p]i:&p="/";$[#i;(1+*|i)_p;p]}                          / the last name in a path
hdb.dbof:{[p]d:hdb.par p;$[hdb.pok hdb.bn d;hdb.par d;d]}       / a table's database: above its partition when it's in one
hdb.app:{[h;r]p:hdb.sl hdb.p h;$[(~istable r)|iskeyed r;`err"type";0];db:hdb.dbof p;hdb.lk[db;hdb.ap0[p;db;r]];h}
hdb.ap0:{[p;db;r;z]hdb.rc p;$[-2=`fsz p;hdb.ap1[p;db;r];hdb.spl0[p;db;r;0]]}
hdb.ap1:{[p;db;r]c:hdb.cols p;$[(asc c)~asc cols r;0;`err"mismatch"];v:(+r)c;b:`S=@'v;s:$[|/b;hdb.syms db;0#`];nw:$[|/b;[u:?,/?'v@&b;u@&~in[u;s]];0#`];$[#nw;[s:s,nw;hdb.wr[db;(hdb.symf db;s;-1;0)];hdb.symc[db;`fsz hdb.symf db;s]];0];w:{[p;s;c;v]$[`S~@v;(p,"/",$c;s?v;#s;0);(p,"/",$c;v;-1;0)]}[p;s]'[c;v];a:@[{(1b;`acl x)};w;{(0b;x)}];$[a 0;0;"nyi"~a 1;hdb.spl0[p;db;(hdb.dl[p;hdb.syms db]),r;0];`err a 1]}

/ ---- the q names ----------------------------------------------------------
/ `a set 5 and get`a are globals; `:path set x writes a file, and a path ending in / splays a table.
/ A keyed table is 'type to splay, as q's set (it was written unkeyed); `:f set kt writes it whole, keyed. Amber's own
/ splay still writes a keyed table's unkeyed table
set:{[h;v]$[(`s~@h)&~":"=*$h;[.[h;();:;v];h];()~v;[`qlog h;h];[p:hdb.p h;$["/"~*|p;$[iskeyed v;`err"type";splay[p;v]];dset[p;v]];h]]}
/ get reads only the binary format: a file or a table in any other is 'format, never evaluated (q's get never runs a
/ file). dget and dload, Amber's own names, still read the text files Amber wrote before 2.7. A missing file is 'io, as before
get:{[h]$[(`s~@h)&~":"=*$h;. h;[p:hdb.sl hdb.p h;hdb.rp p;$[-2=`fsz p;$[hdb.isd p;hdb.dl[p;hdb.syms hdb.dbof p];`err"format"];hdb.amc p;`rcol p;-1=`fsz p;`err"io";`err"format"]]]}

/ ---- partitioned databases ------------------------------------------------
/ db/<partition>/<table>/<col>, partitions named by a date (2026.01.02) or an int, symbols in db/sym.
hdb.pv:{[p]$p}                                                  / partition value -> directory name
hdb.pok:{[s]d:in[s;"0123456789"];$[0=#s;0;&/d;1;~10=#s;0;(".."~s 4 7)&&/d 0 1 2 3 5 6 8 9;1;0]}   / looks like a partition (the length first: d past its end is 0N, which $[] takes for yes)
hdb.pcn:{[p]$[`d~@p;`date;`int]}                                / the partition column's name
Q.en:{[d;t]d:hdb.sl hdb.p d;dd:+t;{[d;dd;c]$[`S~@dd c;hdb.enum[d;dd c];0]}[d;dd]'cols t;t}
Q.dpft:{[d;p;f;t]d:hdb.sl hdb.p d;v:. t;$[iskeyed v;`err"type";0];v:xasc[f;v];dd:+v;dd:@[dd;f;{`pa x}];c:!dd;c:(,f),c@&~c=f;hdb.splay[d,"/",(hdb.pv p),"/",$t;d;+c!dd c];t}   / f first, as q

/ A partitioned table is a dict naming where it lives: database, table, partition column, the partitions that
/ hold it and its columns. Nothing is read until a query asks: qpsel (select, exec) and ptab map what they need.
hdb.pto:{[db;pc;tn;ps]pv:{. x}'ps;i:<pv;c:hdb.cols db,"/",(ps i 0),"/",tn;`amberpt`db`t`pc`pv`cols!(1b;db;`$tn;pc;pv i;c)}
/ One partition: (rows; columns cs of it as a dict, the partition column left out)
hdb.part:{[pt;cs;p]dir:(pt`db),"/",(hdb.pv p),"/",$pt`t;s:hdb.syms pt`db;c:cs@&~cs=pt`pc;v:{[dir;s;c]`rcol(dir,"/",$c;s)}[dir;s]'c;n:$[#c;#*v;#`rcol(dir,"/",($*pt`cols);s)];(n;c!v)}
/ Partitions pv, columns cs, as one table. One partition is its mapped columns as they are, no copy.
hdb.mat:{[pt;pv;cs]C:(,pt`pc),pt`cols;cs:C@&in[C;cs];$[0=#pv;0#hdb.mat[pt;1#pt`pv;cs];[r:hdb.part[pt;cs]'pv;n:{x 0}'r;d:{x 1}'r;c:cs@&~cs=pt`pc;v:{[d;c],/{[c;x]x c}[c]'d}[d]'c;v:$[in[pt`pc;cs];(,,/n#'pv),v;v];+cs!v]]}
ptab:{[t;pv]pt:$[`s~@t;. t;t];hdb.mat[pt;$[0=#pv;pt`pv;pv];(,pt`pc),pt`cols]}
/ select/exec on a partitioned table. Where-clauses on the partition column alone pick the partitions and are then
/ done with (every row of a kept partition passes them). Only the columns the query names are mapped, all of them
/ for select * or a bare select. Grouped by the partition column, the query runs per partition and the results
/ are stacked: no group spans two partitions, and the partition column is never built row by row.
hdb.refs:{[C;s]s:trim s;$[#s;qrefs[C;s];0#`]}                    / column names in a query part
hdb.js:{[l]$[#l;" "/l;""]}                                / join with spaces, "" for none
hdb.ppr:{[pt;pv;cl]pc:pt`pc;m:&/{[pc;pv;c]qfn[,pc;c](,pc)!,pv}[pc;pv]'cl;pv@&m}
hdb.wsplit:{[pt;wh]C:(,pt`pc),pt`cols;cl:$[#wh;qcut wh;()];isp:{[pc;C;c](qrefs[C;c])~,pc}[pt`pc;C]'cl;pv:$[|/isp;hdb.ppr[pt;pt`pv;cl@&isp];pt`pv];r:cl@&~isp;(pv;$[#r;","/r;""])}
hdb.need:{[pt;txt;sp]C:(,pt`pc),pt`cols;cs:$[(0=#sp)|sp~,"*";C;hdb.refs[C;txt]];$[#cs;cs;1#pt`cols]}
qpexec:{[pt;selp;wh]w:hdb.wsplit[pt;wh];(hdb.mat[pt;w 0;hdb.need[pt;selp," ",w 1;trim selp]];w 1)}
qpsel:{[pt;r3;wh;lim]pc:pt`pc;C:(,pc),pt`cols;w:hdb.wsplit[pt;wh];pv:w 0;wh:w 1;bi:$[r3 2;qcut r3 1;()];pb:bi@&~{[pc;b]b~$pc}[pc]'bi;mr:((#pb)<#bi)&(0<#pv)&~in[pc;hdb.refs[C;(r3 0)," ",(hdb.js pb)," ",wh]];$[mr;hdb.mr[pt;pv;r3;pb;wh;lim];qrun[hdb.mat[pt;pv;hdb.need[pt;(r3 0)," ",(r3 1)," ",wh;trim r3 0]];wh;r3;lim]]}
hdb.mr:{[pt;pv;r3;pb;wh;lim]pc:pt`pc;cs:hdb.need[pt;(r3 0)," ",(hdb.js pb)," ",wh;trim r3 0];r4:(r3 0;$[#pb;","/pb;""];0<#pb);rs:{[pt;cs;wh;r4;p]r:qrun[hdb.mat[pt;,p;cs];wh;r4;""];k:$[iskeyed r;keys r;0#`];u:$[iskeyed r;unkey r;r];(k;+((,pt`pc)!,(#u)#,p),+u)}[pt;cs;wh;r4]'pv;k:(*rs)0;qlim[xkey[(,pc),k;,/{x 1}'rs];lim]}

/ loaddb["db"] maps a database the way q's \l does and returns the names it defined: a partitioned table for
/ each table found under the partitions, a splayed table for each directory with a .d, a value for each file.
loaddb:{[db]db:hdb.sl hdb.p db;$[-2=`fsz db;hdb.lk[db;{[db;z]hdb.rc db;d:*`ldir db;{[db;p]hdb.rc db,"/",p;hdb.rj'(db,"/",p,"/"),/:*`ldir db,"/",p}[db]'d@&hdb.pok'd;hdb.rj'(db,"/"),/:d@&{(~hdb.pok x)&~"."=*x}'d}[db]];0];e:`ldir db;ds:e 0;fs:e 1;pd:ds@&hdb.pok'ds;sd:ds@&{(~hdb.pok x)&~"."=*x}'ds;sd:sd@&{[db;s]-1<`fsz db,"/",s,"/.d"}[db]'sd;fs:fs@&{(~x~"sym")&(~"."=*x)&~".tmp"~-4#x}'fs;a:{[db;s]set[`$s;dload db,"/",s];`$s}[db]'sd;b:{[db;s]set[`$s;dget db,"/",s];`$s}[db]'fs;c:$[#pd;hdb.ldp[db;pd];0#`];a,b,c}
hdb.rows:{[pt]+/{[pt;p]#`rcol (pt`db),"/",(hdb.pv p),"/",($pt`t),"/",$*pt`cols}[pt]'pt`pv}   / a partitioned table's rows: one column's count a partition
hdb.ldp:{[db;pd]pc:hdb.pcn[. *pd];tn:?,/{[db;p]d:*`ldir db,"/",p;d@&{~"."=*x}'d}[db]'pd;{[db;pc;pd;tn]ps:pd@&{[db;tn;p]-2=`fsz db,"/",p,"/",tn}[db;tn]'pd;set[`$tn;hdb.pto[db;pc;tn;ps]];`$tn}[db;pc;pd]'tn}

/ ---- the older value-partitioned layout (one table, dir/<value>/, par.txt) ---
mkd:{`x(("/bin/mkdir";"-p";x);"");x}                         / mkdir -p
partsave:{[dir;t;bc]dir:hdb.sl hdb.p dir;g:?(+t)bc;{[dir;t;bc;v]splay[dir,"/",$v;qwhere[t;((+t)bc)=v]]}[dir;t;bc]'g;dset[dir,"/par.txt";g];dir}
partload:{[dir]dir:hdb.sl hdb.p dir;,/{[dir;v]dload dir,"/",$v}[dir]'parts dir}
parts:{[dir]dget (hdb.sl hdb.p dir),"/par.txt"}                    / a database's partition keys

/ ---- .csv: KDB-X's csv module (2.9.2) --------------------------------------
/ .csv.read file, .csv.read[file;"|"] or .csv.read[file;([frugal:1b])]: the table, every column typed from its text. Every row
/ is looked at, not a sample, so a value the sample missed never turns into a null; the sample only says symbol or string.
/ .csv.infer: what it found, a row a column. The reading is C (`csvt, src/csv.c); this checks the options and passes them on.
csv.defaults:`delimiter`header`types`columns`nrows`sample`frugal`symMaxGranularity`discardEmpty`nulls`dateOrder!(",";1b;"";0#`;0N;5555;0b;10;0b;("N/A";"#N/A";"NULL";"null";"NaN";"nan";"None";"-");`ymd)
csv.dl:{[s]e:-4#s;$[e~".tsv";`c$9;e~".psv";"|";","]}        / no delimiter given: from the file's name
csv.ty:{[c]c:@[c;&c in "bhijfdpuvtncse";{`c$-32+`i$x}];c:@[c;&c="E";:;"F"];$[&/c in "BHIJFDPUVTNCS* ";c;`err"csv: a type is one of BHIJFDPUVTNCS* (a blank leaves the column out)"]}
csv.args:{[a]f:hdb.p a 0;o:$[1=#a;()!();a 1];o:$[`c~@o;(,`delimiter)!,o;o];$[`m~@o;0;`err"csv: options are a delimiter or a dict"];k:!o;b:k@&~k in !csv.defaults;$[#b;`err"csv: unknown option ",$*b;0];u:csv.defaults,o;t:u`types;tn:$[`m~@t;!t;0#`];tc:csv.ty $[`m~@t;,/,'.t;`c~@t;,t;`C~@t;t;""];nl:u`nulls;nl:$[`C~@nl;,nl;nl];d:(`ymd`mdy`dmy)?`$$u`dateOrder;$[d>2;`err"csv: dateOrder is ymd, mdy or dmy";0];((f;$[`delimiter in k;*,u`delimiter;csv.dl f];(0+u`header;0+u`frugal;0+u`discardEmpty;u`sample;u`symMaxGranularity;d);nl;tn;tc;(),u`columns);u`nrows)}
csv.rd:{[a]v:csv.args a;t:(`csvt(v 0))0;$[^v 1;t;((v 1)&#t)#t]}
csv.inf:{[a]v:csv.args a;r:`csvt(v 0);t:r 0;i:r 1;([]column:cols t;index:!#cols t;qtype:i 0;empty:i 1;distinct:i 2;maxw:i 3)}
csv.read:('[csv.rd;enlist])
csv.infer:('[csv.inf;enlist])
