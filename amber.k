/ ============================================================================
/ Amber standard library  -  the q vocabulary of the Amber array language.
/ (c) 2026 the Amber authors.  GNU AGPLv3 (see LICENSE and NOTICE).
/ One definition per line (an Amber statement is a line).  Loaded at startup.
/ ============================================================================

/ ---- scalar / monadic primitives ------------------------------------------
neg:{-x}
not:{~x}
Q.ne:{~x=y}                                     / q's x<>y, x>=y, x<=y: the parser reads them after a noun as these (src/p.c)
Q.ge:{~x<y}
Q.le:{~x>y}
Q.sig:{`err$[`s~@x;$x;`c~@x;,x;x]}
Q.cmp:{[f;g]$[g~enlist;`vcmp(f;g);{[f;g;x]f g x}[f;g]]}   / q's composition '[f;g]; with enlist it takes 1 to 8 arguments, as q (2.9.2) (the parser reads a ' then [ that starts an expression as this)            / q's signal '"boom" or '`boom (the parser reads a ' that starts an expression as this)
null:{^x}
reciprocal:{1%x}
sqrt:{%x}
floor:{_x}
ceiling:{-_-x}
signum:{(x>0)-x<0}
abs:{`abs x}
exp:{`exp x}
log:{`ln x}
sin:{`sin x}
cos:{`cos x}
tan:{`tan x}
asin:{`asin x}
acos:{`acos x}
atan:{`atan x}
til:{$[`i~@x;$[x<0;`err"domain";!x];!x]}   / til -1 is 'domain, as q
enlist:{,x}
string:{$[(@x)in`f`F`i`I;`qst x;`A~@x;string'x;$x]}   / numbers as q prints them: 1.0 is "1", 0N "", floats to 7 digits (`qst, src/w.c)
qtyn:`i`I`f`F`c`C`s`S`d`t`n`h`j`y`e`D`T`N`H`J`Y`E`A`m`M`o`u`v`w`p`q`r`x!-7 7 -9 9 -10 10 -11 11 -14 -19 -12 -17 -18 -13 -16 14 19 12 17 18 13 16 0 99 98 100 101 102 103 104 105 106 112
qnf:{(#x)=x?y}   / y not found in x: q's ? gives the count for a miss (2.9.0; it was 0N, and ^x?y read it)
qta:`d`t`n`h`j`y`e;qtv:`D`T`N`H`J`Y`E;qtl:qta,qtv;qlo:qtv!qta   / a temporal atom's letter, its list's (2.9.0), both; a list's letter to its atom's
/ Amber's temporal letters: `d`t`n`h`j`y`e, a date, time, timestamp, minute, second, month, timespan (q's d t p u v m n)
qkwt:`abs`all`any`avg`ceiling`count`cos`deltas`dev`distinct`enlist`exp`first`flip`floor`group`inv`key`last`log`max`maxs`min`mins`neg`not`null`prd`prds`prev`ratios`reciprocal`reverse`sin`sqrt`string`sum`sums`tan`type`var`where`value`attr`differ`fills`within`like`in`wavg`wsum`union`ss`lj!101 105 105 101 105 101 101 109 101 101 101 101 101 101 101 101 101 101 101 101 101 108 101 108 101 101 101 101 108 109 109 101 101 101 101 101 101 108 101 101 101 101 101 104 105 108 101 101 101 101 101 105 101 104   / q's type of its keywords that are not 100h (a lambda's): 101 for most
type:{$[`A~t:@x;$[#x;$[(u:@*x)in`d`t`n`h`j`y`e;$[&/u=@'x;0-qtyn u;0];0];0];(t in`o`p`q`r`u`v`w`x)&#w:&{x~@[{. x};y;{0b}]}[x]'!qkwt;qkwt(!qkwt)@*w;qtyn t]}   / q's type numbers (7 for ints, -9 a float, 98 a table; a general list of one temporal kind as q's vector of it, 14 for dates); @x gives Amber's letters
key:{$[(`s~@x)&":"~*$x;$[-2=s:`fsz 1_$x;asc`$,/`ldir 1_$x;-1<s;x;()];(@x)in`I`F`C`S;(`long`float`char`symbol)@`I`F`C`S?@x;!x]}   / key of a list is its type's name, as q
value:{. x}
first:{*x}
last:{*|x}
reverse:{|x}
distinct:{$[isat x;`err"type";[a:`at x;r:?x;$[a~`s;`s#r;in[a;`u`g];`u#r;`#r]]]}   / An atom: 'type as q (?5 is a random deal); q's attributes: `s stays, `u and `g give `u
group:{$[isat x;`err"type";=x]}     / =5 is the unit matrix
where:{&x}
flip:{$[`m~@x;$[`M~@!x;+x;&/isat'. x;`err"rank";+x];1=#x;$[isat x;`err"rank";+x];+x]}   / A dict of atoms: 'rank as q (+ makes one-row columns)
count:{$[`m~@x;$[`amberpt~*!x;hdb.rows x;#x];#x]}   / a partitioned table counts its rows, as q (2.9.0; it was 6, its dict's keys)
mod:{$[`i~@y;$[y>0;y!x;y<0;0-(0-y)!0-x;$[isat x;$[`f~@x;0n;0N];(#x)#$[`F~@x;0n;0N]]];qmd[x;y]]}   / q's: the sign of the divisor (7 mod -3 is -2), 0N by 0
qmd:{[x;y]$[(@y)in`f`F;$[(@x)in`f`F;x-y*_x%y;x-y*div[x;y]];(@x)in`f`F;x-y*_x%y;[r:x-y*idiv[x;y];$[|/0=y;@[r;&0=y;:;0N];r]]]}   / a float or a list divisor
idivv:{[x;y]x:$[`i~@x;(#y)#x;x];n:(^x)|^y;x0:0^x;y0:1^y;z:&y0=0;s:y0<0;x1:x0*1-2*s;y1:1|y0*1-2*s;q:-9223372036854775807|_x1%y1;r:x1-q*y1;d:_r%y1;q:q+d;r:r-d*y1;q:q-r<0;r:x1-q*y1;q:q+~r<y1;q:@[q;z;:;0N];@[q;&n;:;0N]}   / ints by an int vector, exactly: the float quotient, corrected by the exact (wrapped) remainder
idiv:{$[(`I~@y)&~qnf[`i`I;@x];$[#y;$[(&/~^y)&&/~^x;$[(&/9007199254740992>{x|-x}x)&(0<&/a)&&/9007199254740992>a:{x|-x}y;_x%y;idivv[x;y]];idivv[x;y]];_x%y];~`i~@y;_x%y;qnf[`i`I;@x];_x%y;^y;$[`i~@x;0N;(#x)#0N];y=0;$[`i~@x;0N;(#x)#0N];y<0;idiv[-x;-y];[r:`fdv(x;y);$[`i~@x;$[^x;0N;r];0N=&/x;@[r;&^x;:;0N];r]]]}   / floor division, exact for ints over an int or ints (-8! -9! are other verbs); else through the float quotient
div:{$[(@x)in`t`h`j`e`T`H`J`E;qtmk[@x;div[`i$x;$[(@y)in qtl;`i$y;y]]];(@x)in`f`F;fdiv0[x;$[`i~@y;$[^y;0n;y];`I~@y;@[`f$y;&^y;:;0n];y]];(@y)in`f`F;idiv[x;rnd0 y];idiv[x;y]]}   / as q: an int by a float divisor rounds it; a float dividend floors as a float
rnd0:{`rnd x}   / round half away from zero, as q's `long$ of a float (`rnd, src/w.c: one pass)
fdiv0:{q:x%y;r:`f$_q;$[`f~@q;$[(^q)|^_q;0n;r];@[r;&^q;:;0n]]}   / floor of a float quotient through an int, kept a float, as q does
xbar:{$[(@x)in qta;xbar[`i$x;y];(@y)in qtl;qtmk[@y;xbar[x;`i$y]];(`A~@y)&#y;$[&/(@'y)in`d`t`n`h`j`y`e;xbar[x]'y;xbq[x;y]];0~x;$[isat y;0N;(#y)#0N];(`I~@x)&|/0=x;@[xbq[@[x;&0=x;:;1];y];&0=x;:;0N];xbq[x;y]]}   / A float width or value gives floats, as q (digest #67); a width of 0 0N; a temporal stays one, a temporal width is its number (0D00:05:00.000000000 xbar t)
xbq:{r:xbi[x;y];$[|/((@x),@y)in`f`F;`f$r;r]}
qtmk:{[k;v]$[k in`d`D;`mkd v;k in`t`T;`mkt v;k in`n`N;`mkp v;k in`h`H;`mku v;k in`j`J;`mkv v;k in`y`Y;`mkm v;`mkn v]}   / an int back to a temporal of kind k
xbi:{r:x*idiv[y;x];$[`i~@x;$[`I~@y;$[^x;xbn[x;y;r];0N=&/y;xbn[x;y;r];r];xbn[x;y;r]];xbn[x;y;r]]}   / A null width or value gives a null (0N*0N wraps to 0); ints with no null: just the product
xbn:{[x;y;r]m:(^x)|^y;$[~|/m;r;(@r)in`i`f;$[(`f~@r)|(`f~@x)|`f~@y;0n;0N];@[r;&m;:;$[`I~@r;0N;0n]]]}
xlog:{(`ln y)%`ln x}
xexp:{[x;y]$[~y=_y;`exp y*`ln x;[e:$[y<0;-y;y];r:*{0<x[2]}{(x[0]*$[2!x[2];x[1];1.0];x[1]*x[1];_x[2]%2)}/(1.0;1.0*x;e);r:$[y<0;1%r;r];r]]} / always a float, as q; x xexp y = x^y; fast squaring for integer y, exp/ln for fractional. An integer base to a non-negative integer power comes back as an INTEGER while the squaring is still exact (below 2^53); past that, or for a fractional/negative exponent, it stays a float. Load euler.k to get the exact bignum answer beyond 2^53.
round:{[d;x]p:*/d#10;(_0.5+x*p)%p}

/ ---- aggregations ----------------------------------------------------------
/ issue #14: the q-named aggregates skip nulls, as q's do (the k primitives +/ &/ |/ keep k's nulls):
/ on an int or float list a null takes the verb's identity, so it changes nothing (avg leaves it out)
dcv:{[f;x]$[`m~@x;(!x)!f@. x;+(!+x)!f'. +x]}   / f of a dict's (or keyed table's) values under its keys, or of each column of a table, as q's list functions
nid:{[x;i;f]$[`I=@x;$[0N=&/x;i^x;x];`F=@x;$[^&/x;f^x;x];x]}           / x with its nulls filled by i (ints) or f (floats); one &/ finds whether there are any (0N is the least int, and &/ takes NaN as the least float)
sum:{$[0=#x;$[`F=@x;0.0;`A=@x;();(@x)in`T`H`J`E;qtmk[@x;0];(@x)in qtv;`err"type";0];(@x)in`T`H`J`E;[v:x@&~^x;$[#v;+/v;qtmk[@x;0]]];`F=@x;$[^s:+/x;+/0.0^x;s];`I=@x;`sumn x;+/nid[x;0;0.0]]}   / sum 0N 1 is 1; a float sum is NaN only when a NaN is in it; empty: keep the float type
prd:{$[0=#x;$[`F=@x;1.0;`A=@x;();1];`F=@x;$[^r:*/x;*/1.0^x;r];`I=@x;`prn x;*/nid[x;1;1.0]]}   / Nulls skipped; empty: keep the float type
min:{$[`I=@x;$[0N=m:&/x;&/9223372036854775807^x;m];`F=@x;$[^m:&/x;&/0w^x;m];(@x)in qtv;$[&/n:^x;*0#x;&/x@&~n];&/x]}   / min 0N 5 is 5; all nulls: the largest int (q 0W); no nulls: just &/
max:{$[`I=@x;$[0N=m:|/x;-9223372036854775807;m];`F=@x;$[^m:|/x;-0w;m];(@x)in qtv;$[#x;|/x;*0#x];|/x]}   / a null is the least, so |/ skips it unless all are null (then -0W, -0w)
avg:{$[`I=@x;$[0N=&/x;avgn x;(+/0.0+x)%#x];`F=@x;$[^s:+/x;avgn x;s%#x];#x;$[qnf[`d`t`n`h`j`y`e;@*x];(+/0.0+x)%#x;avg`i$x];0n]}   / the non-null items, summed as floats, like q (an int64 +/ can wrap); none: 0n (an empty general list too, as q: an empty temporal column is one); a temporal list: its numbers' (days, ms, ns), as q
avgn:{v:x@&~^x;$[#v;(+/0.0+v)%#v;0n]}
/ fused dot (`wsm) when both sides are float vectors: no product vector is
/ built, so the 80MB temporary `+/x*y` writes and re-reads never exists.
/ wsum, wavg: a pair with a null is skipped (its weight too). `wsm gives NaN for floats or 0N for ints when one is in
wsum:{r:wsi[x;y];$[`i~@r;`f$r;r]}   / A float, as q (ints gave an int, digest #67)
wsi:{$[(`F=@x)&`F=@y;$[^r:`wsm(x;y);wsp[x;y];r];(`I=@x)&`I=@y;$[0N=r:`wsm(x;y);wsp[x;y];r];`hnl[x]|`hnl y;wsp[x;y];+/x*y]}
wavg:{$[(`F=@x)&`F=@y;$[^r:(`wsm(x;y))%+/x;wvp[x;y];r];(`I=@x)&`I=@y;$[0N=r:`wsm(x;y);wvp[x;y];r%+/x];`hnl[x]|`hnl y;wvp[x;y];#y;(+/x*y)%+/x;0n]}
wsp:{m:&~(^x)|^y;+/x[m]*y m}   / (an int 0N*y wraps, so the pairs go before the product)
wvp:{m:&~(^x)|^y;(+/x[m]*y m)%+/x m}
var:{$[#x;[d:{x*x}x-avg x;$[`F=@d;$[^s:+/d;$[^r:avgn d;0.0%+/~^x;r];s%#d];0n~r:avg d;0.0%+/~^x;r]];(`F=@x)|`I=@x;[d:{x*x}x-avg x;$[^s:+/d;$[^r:avgn d;0.0%+/~^x;r];s%#d]];0n]}   / avg d, its float path inline; an infinite or NaN mean leaves no square: 0f over the non-nulls, as q (#83 Q10); a non-empty list takes that path at the cost of one count; none: 0n, as avg (an empty temporal column, a general list, cannot take x-avg x), but an empty int or float list as before
dev:{sqrt var x}
svar:{$[`F=@x;$[^0*s:+/x;svp x;[n:#x;(n*(+/{x*x}x-s%n)%n)%-1+n]];`hnl x;svp x;(n*var x)%-1+n:#x]}   / n counts the non-nulls; floats: var's own sum (an infinite or NaN sum: svp, whose var is q's), and avg of the squares inline (they are finite)
svp:{v:x@&~^x;n:#v;(n*var v)%-1+n}
sdev:{sqrt svar x}
/ cov, scov, cor: pairs with a null dropped, then centred (avg[x*y]-avg[x]*avg y lost digits far from 0);
/ `cvm gives (sxy;sxx;syy;n) for int and float lists, anything else takes the k way
cvk:{(|/`F`I=@x)&|/`F`I=@y}
pdr:{$[(|/^x)||/^y;[m:&~(^x)|^y;(x m;y m)];(x;y)]}
cov:{$[cvk[x;y];[r:`cvm(x;y);r[0]%r 3];[p:pdr[x;y];x:p 0;y:p 1;avg(x-avg x)*y-avg y]]}
scov:{$[cvk[x;y];[r:`cvm(x;y);r[0]%0|-1+r 3];[p:pdr[x;y];n:#x:p 0;y:p 1;(n*avg(x-avg x)*y-avg y)%-1+n]]}   / no pair or one: 0n, as q (0|: 0%0, not 0%-1, which is -0.0)
cor:{$[cvk[x;y];[r:`cvm(x;y);r[0]%sqrt r[1]*r 2];[p:pdr[x;y];a:p[0]-avg p 0;b:p[1]-avg p 1;(avg a*b)%sqrt avg[a*a]*avg b*b]]}
med:{$[isat x;0.0+x;0=#x;0n;[a:x@<x;n:#a;m:_n%2;$[2!n;0.0+a m;avg a@m-1 0]]]}
all:{$[#x;~|/x=0;1]}   / All of an empty list is 1, as q
any:{$[#x;~&/x=0;0]}   / any () is 0, as q
sums:{$[`F=@x;$[^*|r:+\x;+\0.0^x;r];`I=@x;$[`hnl x;+\0^x;+\x];|/`m`M=@x;dcv[sums;x];+\nid[x;0;0.0]]}   / A null adds 0; floats: the last sum is NaN only if a NaN is in
prds:{$[`F=@x;$[^*|r:*\x;*\1.0^x;r];`I=@x;$[`hnl x;*\1^x;*\x];|/`m`M=@x;dcv[prds;x];*\nid[x;1;1.0]]}
mins:{$[|/`m`M=@x;dcv[mins;x];&\nid[x;9223372036854775807;0w]]}   / mins 0n 1.0 is 0w 1.0, as q
maxs:{$[|/`m`M=@x;dcv[maxs;x];|\nid[x;-9223372036854775807;-0w]]}
deltas:{$[`m~@x;dcv[deltas;x];$[1=#x;isat x;0b];x;(@x)in`D`Y;deltas`i$x;(@x)in qtv;qtmk[$[`N~@x;`e;@x];deltas`i$x];(`A~@x)&(`d~@*x)|`y~@*x;deltas`i$'x;(`A~@x)&(@*x)in`d`t`n`h`j`y`e;qtmk[$[`n~k:@*x;`e;k]]'deltas`i$'x;#x;$[`F=@x;x-0.0,-1_x;`M=@x;dcv[deltas;x];`dlt x];x]}   / the zero in front has x's type: 0, before floats made a general list (576 ms on 10M); 0^ as 0*0w is 0n; floats: a float zero, so neither; a table by column; any other list `dlt: ints in one pass, nulls as q, a general list of int lists by row, nulls as q, the rest as x-(0^0*1#x),-1_x gave
ratios:{$[`m~@x;dcv[ratios;x];$[1=#x;isat x;0b];x;#x;x%(,1.0),0.0+-1_x;`M=@x;0.0+x;0#0.0]}   / empty: an empty float list, as q (digest #67), an empty table its columns as floats; floats all through (1, before floats was a general list)
differ:{$[`m~@x;dcv[differ;x];isat x;1b;~#x;!0;|/`I`S`C=@x;1b,~(1_x)=-1_x;`F=@x;1b,~((1_x)=-1_x)|(^1_x)&^-1_x;@[~~':x;0;:;1b]]}   / The first item always differs, a null too; typed lists compare shifted (NaN matches NaN, as ~); empty: an empty boolean list, as q (so ()!() gives ()!`boolean$())
prev:{$[`m~@x;dcv[prev;x];isat x;x;-1_(,x@#x),x]}   / An atom comes back as is, as q; a dict or keyed table: by its values; the null is the list's own (x@#x), not 0N
next:{$[`m~@x;`err"type";isat x;x;1_x,,x@#x]}   / A dict or keyed table: 'type as q

/ ---- ranking / ordering ----------------------------------------------------
rank:{$[1=#x;$[isda x;`err"rank";<<x];<<x]}   / An atom: 'rank as q (<5 is 5; <`a opens a file); a function: the primitive's 'type; isda only when #x is 1
iasc:{$[1=#x;$[isda x;`err"rank";<x];<x]}
idesc:{$[1=#x;$[isda x;`err"rank";>x];>x]}
dsrt:{$[y;|`srt@|x;`srt x]}                     / a dict sorted by value: its keys go with their values (x@<x would look each key up again); `srt indexes both in C, as k i applied keys or values of two or three functions as a train; > is |<| (ties in index order)
asc:{$[`m~@x;dsrt[x;0];1=#x;$[isda x;`err"rank";`srt x];`srt x]}
desc:{$[`m~@x;dsrt[x;1];1=#x;$[isda x;`err"rank";x@>x];x@>x]}
xrank:{$[$[1=#y;isda y;0b];`err"rank";_y*x%#y:<<y]}
xprev:{$[`m~@y;$[(~#y)&(@!y)in`A`I;. y;`err"type"];1=#y;$[isda y;`err"rank";y[(!#y)-x]];y[(!#y)-x]]}   / An empty dict whose keys q can index by position: its values, as q (xprev[1;()!()] is ()); any other dict or keyed table 'type
rotate:{$[`m~@y;`err"type";0=#y;y;$[1=#y;isda y;0b];`err"rank";0=n:(#y)!x;y;(n_y),n#y]}   / A multiple of the count: y as is; a dict or keyed table: 'type as q

/ ---- membership / set ops --------------------------------------------------
/ x in y : which elements of x are members of y.
/ y is ENLISTED when it is an atom.  Without that, an atom y fell through the
/ C membership kernel (which takes a vector set) onto the `~^y?x` fallback --
/ and with y an integer atom `y?x` is not find, it is k's RANDOM DEAL, so
/   1 2 3 in 2   ->  1 1      (two random picks, wrong values AND wrong length)
/   `a`b`c in `b ->  'domain
/ silently in the first case.  Every set operation below is built on `in`, so
/ `except`, `inter` and `union` were wrong for an atom argument too:
/   1 2 3 except 2  ->  !0    where q gives  1 3
/ q accepts an atom on the right of all four, so this is parity as well as a fix.
isatm:{"a"<*$@x}                                  / type symbol lowercase -> atom
isat:{("a"<*$@x)&~`m=@x}                          / An atom, not a dict
in:{$[`M=@y;inT[x;y];`m=@y;in[x;. y];[y:$[isatm y;,y;y];$[0=#y;$[isat x;0b;(#x)#0b];[r:`memb(x;y);$[`A~@r;$[`A~@y;inA[x;y];~qnf[y;x]];r]]]]]}   / 2.1: one-pass C membership; K fallback for other types. A dict y: its values, as q
/ x in a table y: x a table (its rows) or a dict (one row), matched by column name, as q; other columns are 'mismatch
inT:{[x;y]c:!y;$[~|/`M`m=@x;`err"nyi";~(c@<c)~k@<k:!x;`err"mismatch";~qnf[(+y c);$[`M=@x;+x c;x c]]]}
/ x in a general list y: y?x is 'rank for an x (or an item of x) of lower rank than y's items; that is not found, as q:
/ (1 2;3) in (1 2;3 4) is 1 0 (digest #53). Strings in strings (all items vectors) keep the one find
inA:{[x;y]k:rk y;l:rk x;$[(k<2)|l=k-1;~qnf[y;x];l<k-1;|/x~/:y;(k=2)&&/(@'x)in`I`F`C`S;~qnf[y;x];|/x~/:y;1b;inA[;y]'x]}
rk:{$[`A~@x;$[#x;1+rk@*x;1];|/`m`M=@x;rk@. x;isatm x;0;1]}   / rank by first items, as find reads it (urnk, src/f.c)
isda:{(isat x)&~(@x)in`o`p`q`r`u`v`w}             / A data atom: not a dict, not a function
/ 2.1: fused group aggregates. `gagg (src/o.c) does acc[group]op=v in ONE pass
/ with the same first-appearance key order as =k; each wrapper keeps the
/ portable K definition as its fallback for shapes the kernel declines; that
/ path skips nulls as the kernel and q do: each group is reduced as before (+/ &/ |/), and only when a null shows
/ in the answers (NaN, 0N) again with amber.k's sum avg min max, which skip them; 64-bit ints whose sum would wrap a
/ 0N take those at once when `hnl finds one. In a general list each group is reduced as it comes out: one that stays
/ general by +/ as before, one that comes out ints or floats by sum or avg.
gsum:{[k;v]r:`gagg(`sum;k;v);$[#r;(r 0)!r 1;`A=@v;{[v;i]u:v i;$[`A=@u;+/u;sum u]}[v]'=k;$[`I=@v;`hnl v;0b];{[v;i]sum v i}[v]'=k;[r:{[v;i]+/v i}[v]'=k;$[|/^. r;{[v;i]sum v i}[v]'=k;r]]]}
gavg:{[k;v]r:`gagg(`avg;k;v);$[#r;(r 0)!r 1;`A=@v;{[v;i]u:v i;$[`A=@u;(+/u)%#u;avg u]}[v]'=k;$[`I=@v;`hnl v;0b];{[v;i]avg v i}[v]'=k;[r:{[v;i](+/v i)%#i}[v]'=k;$[|/^. r;{[v;i]avg v i}[v]'=k;r]]]}
gmin:{[k;v]r:`gagg(`min;k;v);$[#r;(r 0)!r 1;[r:{[v;i]&/v i}[v]'=k;$[|/^. r;{[v;i]min v i}[v]'=k;r]]]}
gmax:{[k;v]r:`gagg(`max;k;v);$[#r;(r 0)!r 1;[r:{[v;i]|/v i}[v]'=k;$[|/^. r;{[v;i]max v i}[v]'=k;r]]]}
gcount:{[k]r:`gagg(`count;k;k);$[#r;(r 0)!r 1;#:'=k]}
gfirst:{[k;v]r:`gagg(`first;k;v);$[#r;(r 0)!r 1;{[v;i]*v i}[v]'=k]}
glast:{[k;v]r:`gagg(`last;k;v);$[#r;(r 0)!r 1;{[v;i]*|v i}[v]'=k]}
/ within[x;(lo;hi)] -- inclusive range test, the q verb of the same name.  Used
/ by every time-range query (Grafana panels, amberd clients) and previously
/ missing, so those queries died on an undefined name.  Bracket form only: user
/ verbs are never infix here (see the REPL's \h note), so it is within[t;(a;b)],
/ not  t within (a;b).
within:{[x;r]$[isat x;(~x<r[0])&~x>r[1];[w:`wtn(x;r);$[isat w;(~x<r[0])&~x>r[1];w]]]}   / one C pass for numbers (2.7)
except:{y:$[`m=@y;. y;y];$[cxk[x;y];x;`A~@x;[m:&~in[@'x;cxt y];ixg[x;&~@[(#x)#0b;m;:;$[#m;ini[x m;y];!0]]]];x@&~ini[x;y]]}   / Chars against numbers share nothing: x as it is, as ngn/k (q: the same for an atom y, 'type for a list y); in a general x, only items that can match are looked for (digest #64)
cxk:{c:`c`C;n:`i`I`f`F;((|/c=@x)&|/n=@y)|(|/n=@x)&|/c=@y}
cxt:{c:`c`C;n:`i`I`f`F;$[|/c=@x;n;|/n=@x;c;0#`]}   / the types that share no item with x
inter:{ixg[x;&ini[x;y]]}
ixg:{$[(`A~@x)&0=#y;();x y]}   / x at y; none of a general x is (), as q (x@!0 keeps the prototype of x's first item, as ngn/k: 0#,0N 0N)
ini:{y:$[`m=@y;. y;isatm y;,y;y];r:in[x;y];a:(isat r)&~isat x;$[(`A~@r)|a&(rk x)=rk y;{|/x~/:y}[;y]'x;a;`err"type";r]}   / a flag per item of x: one found only in parts ((1 2;3) in (3;5) is (0 0;1)) is not in y
/ in gives one flag for a list x one item of y (1 2 3 in (1 2;3)): 'type, as q's where 1b; x found whole among items of its own rank (#29) goes item by item, as q
union:{distinct x,y}
raze:{$[isat x;,x;,/x]}
sublist:{$[$[1=#y;isat y;0b];$[|/^x;`err"type";abs x;y;0#y];[n:(abs x)&#y;$[x<0;$[`I=@x;$[`m=@y;sublist[x;!y]!sublist[x;. y];[i:*x;y i+!0|x[1]&(#y)-i]];(0-n)#y];n#y]]]}   / An atom comes back as is, as q (0 sublist 5 is !0); a null or symbol count: 'type, as q; a (start;count) pair: the items from start, as q (a pair is a list, so x<0 is true for it)
cross:{,/x,/:\:y}
/ q's adverb words, defined as q defines them (#83 Q11): last each x is last'x, and infix like any named dyad
/ each: count first sum max min avg over a list of nonempty int or float lists go through the primitive's own each
/ (sum each of 100k short int lists took 19 ms, 2 in q). The answer stays the word's: an item where a null or a NaN
/ could make the primitive's differ is the word's own (`ewt says which kind the items are, and whether an int one
/ holds a 0N). Any other x or y, or a word redefined: x'y, as it was. each is a verb (src/w.c ech2), so a call is no lambda
qew:(count;first;sum;max;min;avg)
each:`ech[]   / the verb in src/w.c (ech2): f'y, and for a lambda over 16 or more items qewf first (? on a general list is 0N for a miss)
qewf:{[i;y]$[i<2;$[i;*'y;#'y];[t:`ewt y;$[`J=t;qewi[i;y;2];`I=t;qewi[i;y;0];`i=t;qewi[i;y;1];`F=t;qewF[i;y];(qew i)'y]]]}
qewi:{[i;y;h]$[i=2;$[h=1;qewx[2;y;&0N=&/'y;+/'y];+/'y];i=3;qewx[3;y;();|/'y];i=4;[r:&/'y;qewx[4;y;&0N=r;r]];h=2;(0.0++/'y)%#'y;[r:(+/'0.0+y)%#'y;$[h;qewx[5;y;&0N=&/'y;r];r]]]}   / ints (h 1: a 0N somewhere; 2: every sum exact as a float, so avg is it over the count)
qewF:{[i;y]r:$[i=2;+/'y;i=3;|/'y;i=4;&/'y;(+/'y)%#'y];qewx[i;y;&^r;r]}   / floats: a NaN answer is the word's own
qewx:{[i;y;m;r]$[i=3;$[`F=@r;@[r;&^r;:;-0w];@[r;&0N=r;:;-9223372036854775807]];#m;@[r;m;:;(qew i)'y m];r]}   / max: an all-null item is -0W (-0w), as max's
over:{x/y}
scan:{x\y}
prior:{x':y}

/ ---- table predicates & basics ---------------------------------------------
istable:{`M=@x}
isdict:{`m=@x}
iskeyed:{$[`m=@x;`M=@!x;0]}
cols:{$[iskeyed x;(!!x),!.x;`m~@x;$[`amberpt~*!x;(,x`pc),x`cols;!x];!x]}   / 2.9.0: a partitioned table's are its partition column and its columns, as q
keys:{$[iskeyed x;!!x;0#`]}
rows:{+. x}
atr:{[t;i]+(cols t)!{y@x}[i]'. t}
/ A column the table lacks is an error named after it, as q (xasc added a column of nulls, xdesc ignored it)
hasc:{[c;t]m:c@&~in[c;cols t];$[#m;`err@$*m;0]}
xkey:{[k;t]k:k,();hasc[k;t];$[0=#k;unkey t;[d:+t;(+k#d)!+(except[cols t;k])#d]]}   / () xkey t -> unkey (q idiom)
unkey:{$[iskeyed x;+(+!x),+.x;x]}
xcolall:{[nm;t]+nm!. t}
xcols:{[c;t]c:c,();e:(k:cols t)@&~(k:cols t)in c;$[(#k)=(#c)+#e;0;hasc[c;t]];+(c,e)#+t}   / a column t lacks: hasc names it; the counts add up only when there is none. k^c: names, so the primitive, not except
/ xasc / xdesc: `xs (src/a.c) grades the table's key columns with a stable
/ multi-column LSD radix sort straight off the columns' raw C arrays -- no
/ per-row K objects, no boxed comparisons -- and returns () when it meets a
/ column type it does not handle, in which case the original `<+(+t)c` grade
/ below still runs.  Symbol columns are collated BY NAME (via a dense rank of
/ the DISTINCT ids), which is the collation `<` on a symbol vector gives and the
/ one ajsorted's contiguity note assumes.  Descending is the same sort with
/ complemented keys, which reproduces `>`'s "ties in ascending index order".
xasc:{[c;t]$[iskeyed t;xkey[cols@!t;xasc[c;unkey t]];[c:c,();hasc[c;t];s:c#+t;o:`xs(value s;0b);o:$[#o;o;<+s];t:t@o;d:+t;+d,(1#c)!`sa'd@1#c]]}   / 2.9.0: a keyed table sorts too, keyed as it was, as q
xdesc:{[c;t]$[iskeyed t;xkey[cols@!t;xdesc[c;unkey t]];[c:c,();hasc[c;t];s:c#+t;o:`xs(value s;1b);o:$[#o;o;>+s];t@o]]}
fills:{$[|/`m`M=@x;dcv[fills;x];$[2>#x;$[#x;isat x;1b];0b];x;`A=@x;$[`A=@n:^x;fln\x;x@|\(!#x)*~n];x@|\(!#x)*~^x]}   / each null takes the last value before it, as q; a dict by its values, a table by column
fln:{$[isat x;$[(`f=@x)&`I=@y;x^0.0+y;x^y];isat y;$[^y;x;y];~(#x)=#y;`err"length";`A=@n:^y;fln'[x;y];[t:(@x),@y;x:$[t~`I`F;0.0+x;x];y:$[t~`F`I;0.0+y;y];@[y;i;:;x i:&n]]]}   / a list of lists fills position by position from the item before, as q's ^\ (the nulls of y take x's; ints with floats: floats, as q)
attr:{`at x}                                         / q's attr: `s `u `p `g, or ` for none
qtc:`i`f`c`s`C`d`t`n`h`j`y`e!"jfcsCdtpuvmn"
meta:{d:+unkey x;xkey[`c;+`c`t`f`a!(!d;qtc@{@*x}'value d;(#!d)#`;{`at x}'value d)]}   / as q: t the type's char, f the foreign key (none here)
insert:`ins[]                                       / q's insert: a row dict or table lined up by t's column names, its types checked (the verb in src/h.c, ins2)

/ ---- joins -----------------------------------------------------------------
/ jprobe: build (right-key-probe; left-key-probe) for a keyed join in the cheapest
/ representation available -- the raw key column for the single-key case, a joint
/ rank-encoding when the key space is exactly representable, and boxed rows only as
/ a last resort. Extracted from ij so lj and pj get the same fast paths: they used
/ to box EVERY left row (rows[...]) purely to feed `?`, which cost 1.76 s on a 1M x 500
/ left join that q answers in 4 ms.
jprobe:{[kc;kd;td]yc:kd kc;xc:td kc;$[1=#kc;(*yc;*xc);qcard[yc,'xc]<qEXACT;[e:qenc yc,'xc;n:#*yc;(n#e;n _ e)];(rows[+kd];+. kc#td)]}
lj:{[t;kt]$[iskeyed t;xkey[keys t;lj[unkey t;kt]];ljx[t;kt]]}   / a keyed t: its keys kept, as q
ljx:{[t;kt]p:jprobe[keys kt;+!kt;+t];i:(p 0)?p 1;vt:value kt;vc:cols vt;j:$[|/vc in !+t;$[&/m:i<#p 0;`all;(!#i)+(#i)*m];0];+(+t),vc!{[i;j;t;vt;c]r:(vt c)@i;$[~c in !+t;r;(`A~@vt c)&0=#vt c;(+t)c;~(`A~@(+t)c)|(@(+t)c)~@vt c;`err"type";`all~j;$[`A~@(+t)c;(((+t)c),r)(#i)+!#i;r];(((+t)c),r)j]}[i;j;t;vt]'vc}  / a column t has keeps its values where nothing matches; one of another type is 'type, as in q
/ ij: the probe used to box every left row AND every right key row (rows[...])
/ purely to feed `?`.  Both sides are now rank-encoded column-wise -- jointly,
/ over one shared code space -- so the lookup is a native vector `?` on a flat
/ integer vector.  Single-key joins (the common case) skip the encode entirely
/ and probe the raw key column.
ij:{[t;kt]kc:keys kt;kd:+!kt;td:+t;yc:kd kc;xc:td kc;p:$[1=#kc;(*yc;*xc);qcard[yc,'xc]<qEXACT;[e:qenc yc,'xc;n:#*yc;(n#e;n _ e)];(rows[!kt];+. kc#td)];i:(p 0)?p 1;j:&i<#p 0;+(+atr[t;j]),(cols value kt)!{y@x}[i@j]'value value kt}
gc:{[t;n;ot;c]$[in[c;cols t];(+t)c;n#0#(+ot)c]}
uj:{[x;y]$[iskeyed x;ujk[x;y];[c:distinct cols[x],cols y;+c!{[x;y;c]gc[x;#x;y;c],gc[y;#y;x;c]}[x;y]'c]]}
/ keyed tables (issue #19), as q's lj[(?(!x),!y)#x]y: x's rows at the union of the keys (a row of nulls for a key only y
/ has), then y's rows replace the values of the columns y has at its keys, and its other columns are added (nulls where
/ y has no row). y's key columns go by name; other key columns are 'domain (q: 'mismatch), an unkeyed y is 'type, as q
ujk:{[x;y]$[`M=@. x;0;`err"nyi"];$[iskeyed y;$[`M=@. y;0;`err"nyi"];`err"type"];k:!x;c:!+k;$[(c@<c)~d@<d:!+!y;0;`err"domain"];u:?k,+c#+!y;xkey[c;lj[+(+u),+x u;y]]}
/ pj: a column t has gets kt's matching values added (0 where none); one t lacks just takes them, with a zero of its
/ own type where nothing matches (0+"xy" was ints, a nested column broke); key columns must agree in type (digest #45);
/ a char column in both is 'type, as q's + of chars (was ints)
pj:{[t;kt]kc:keys kt;td:+t;$[&/(@'(+!kt)kc)=@'td kc;0;`err"type"];p:jprobe[kc;+!kt;td];i:(#p 0)^(p 0)?p 1;vt:value kt;vc:cols vt;+td,vc!{[i;t;vt;c]v:vt c;$[c in !t;[z:$[`F~@v;0.0;`C~@v;$[`C~@t c;`err"type";0];0];a:t c;r:a+z^(v,z)@i;$[|/^a;@[r;&^a;:;*0#r];r]];pjn[v;i]]}[i;td;vt]'vc}
pjn:{[v;i]$[`F~@v;0.0^(v,0.0)@i;`I~@v;0^(v,0)@i;`C~@v;(v,`c$0)@i;`A~@v;(v,,0#*v)@i;(v,*0#v)@i]}
ejk:{$[`A~t:@x;$[#x;$[(u:@*x)in`d`t`n`h`j`y`e;u;`C~u;`str;`A];`A];t in qtv;qlo t;t]}   / ej: a key column's kind, its type; a general list (how dates, times and strings are held) has its first item's, else `A, which joins any
ejK:{$[`A~@x;$[1=#?@'x;$[`str~k:ejk x;`C;k];`A];@x]}   / on a mismatch only: a general list's kind if all its items agree, else `A (a mixed column joins any); strings meet chars as before
ejo:{&/(x=y)|(`A=x)|`A=y}
ejs:{$[`str~k:ejk x;`A;k]}   / y's key column: a string column is a general list, which q joins to any (q checks only a typed one)
ejt:{[c;x;y]x:+x;y:+y;$[ejo[ejk'x c;ejs'y c];0;ejo[ejK'x c;ejK'y c];0;`err"type"]}   / ej's check of its key columns' kinds: 'type for two that differ
ej:{[c;x;y]c:c,();p:jprobe[c;c#+y;+x];$[#r:`ejx p;[$[#*r;0;1<#c;ejt[c;x;y];0];+(+atr[x;r 0]),{y@x}[r 1]'c_+y];[ejt[c;x;y];(!#y)~(p 0)?p 0];[i:(p 0)?p 1;j:&i<#p 0;+(+atr[x;j]),{y@x}[i@j]'c_+y];ejm[c;x;y;p]]}   / every matching row of y, in order (keys encoded as lj/ij do); `ejx (src/w.c) finds them in one hash pass over y's keys; other keys: unique ones found as ij finds them, else grouped; key columns of two kinds are 'type, as q (ejt: only when `ejx is not used, or finds nothing for two or more keys)
ejm:{[c;x;y;p]g:=p 0;i:(#g)^(!g)?p 1;n:(#'. g),0;+(+x@&n i),c_+y@,/((. g),,!0)i}   / repeated keys: group y's keys and repeat each row of x for each of its matches

/ ---- asof join (aj/aj0) : y must contain matching + time cols -----------------
/ ajm: as-of match indices.  Native path: the C `aj kernel does a branch-free
/ lower_bound over each group's sorted ns-timestamp slice (src/a.c), eliminating
/ the per-row K bin.  wjbnd supplies the [base,end) group slice per trade row.
/ y must be xasc'd on c (aj does this) so each group's time column is ascending.
/ ---- as-of ordering predicate ------------------------------------------------
/ ajsorted[c;t] -> 1b if table `t` is ALREADY in the order aj/wj need, so the
/ xasc below can be skipped.  aj used to re-sort its right-hand table on every
/ call; on a 2M-row book that is ~1.1s EVEN WHEN THE BOOK IS ALREADY SORTED,
/ which is the normal case for anything coming out of a tick store or an on-disk
/ partition.  `ajs (src/a.c) answers the question in one O(n) pass.
/ It checks the two properties the join machinery actually relies on -- the time
/ column non-decreasing within each run of equal group keys, and each group key
/ confined to ONE contiguous run -- using equality only, so it is independent of
/ how xasc happens to collate symbols.  It errs towards 0b (sort it) for anything
/ it cannot prove, so a false 1b -- the only answer that could corrupt a join --
/ is not reachable.
ajsorted:{[c;t]c:c,();tc:*|c;g:-1_c;d:+t;gc:value g#d;g0:*gc;`ajs(gc;d tc;$[1=#gc;in[`at g0;`s`p];0b])}
/ ajord: xasc only when it will actually change something.  Marks the result `s
/ so the attribute survives for callers that inspect it (meta/`at).
ajord:{[c;t]$[ajsorted[c;t];t;xasc[c;t]]}
ajmK:{[c;x;y]c:c,();g:-1_c;tc:*|c;yt:tjnum(+y)tc;xt:tjnum(+x)tc;yg:$[#g;=rows[g#+y];(,0)!,!#y];xg:$[#g;=rows[g#+x];(,0)!,!#x];{[yt;xt;yg;xg;acc;gk]yi:yg gk;xi:xg gk;b:(yt yi)'(xt xi);@[acc;xi;:;(yi,0N)@b]}[yt;xt;yg;xg]/[(#x)#0N;!xg]}  / pure-K reference
tjnum:{$[`~k:tjk x;0#0;k in`d`t`n`h`j`y`e;`i$x;x]}  / a column of dates, times or timestamps as their numbers (days, ms, ns), as the kernels read it (for wjK and ajmK, the pure-K paths)
tjk:{$[`A~@x;$[#x;$[(1=#?t)&(*t:@'x)in`d`t`n`h`j`y`e;*t;`A];`];(@x)in qtv;qlo@@x;@x]}  / a time column's kind: `d `t `n when every item is a date, a time or a timestamp; ` for an empty generic list
tjmx:{[x;k]$[`A~k;|/(@'x)in`d`t`n`h`j`y`e;0b]}  / a generic column holding a date, time or timestamp among items of other kinds (or ::)
tjsame:{[a;b]p:tjk a;q:tjk b;$[tjmx[a;p]|tjmx[b;q];`err"type";(p~q)|(`~p)|`~q;::;(p in`d`t`n`h`j`y`e)|q in`d`t`n`h`j`y`e;`err"type";::]}  / 'type when one side is temporal and the other is not the same kind
ajm:{[c;x;y]c:c,();g:-1_c;tc:*|c;b:wjbnd[g;x;y];`aj((+y)tc;(+x)tc;b 0;b 1)}
aj:{[c;x;y]c:c,();y:ajord[c;y];m:ajm[c;x;y];vc:except[cols y;c];k:&~^m;+(+x),vc!{[m;k;x;yd;c]r:(yd c)@m;$[c in !+x;@[(+x)c;k;:;r k];r]}[m;k;x;+y]'vc}  / a column x has keeps its values where nothing matches
aj0:{[c;x;y]c:c,();y:ajord[c;y];m:ajm[c;x;y];vc:except[cols y;-1_c];k:&~^m;+(+x),vc!{[m;k;x;yd;c]r:(yd c)@m;$[c in !+x;@[(+x)c;k;:;r k];r]}[m;k;x;+y]'vc}   / a row with no quote keeps its own time and every column x has, as q
asof:{[t;d]c:!d;g:-1_c;tc:*|c;td:+t;msk:$[#g;&/({[td;d;c]td[c]=d c}[td;d]'g);(#t)#1b];i:&msk&~td[tc]>d tc;(except[cols t;c])#t[$[#i;i@*|&m=|/m:td[tc]i;0N]]}  / the latest at or before: the last row whose time is the greatest; with none, nulls (as aj, and q)

/ ---- window join wj : w=(begins;ends) aligned to t rows -----------------------
/ VECTORISED window lookup: quotes are xasc'd on c, so within each group the time
/ column is ascending -> the [w0,w1] slice is found with two bin (') searches
/ instead of an O(group) scan per row (same technique that made aj ~6x faster).
/ Result keeps the t-side `time` column, so it auto-renders HH:MM:SS.mmm.
/ window join.  w=(begins;ends) aligned to t rows; aggs=list of (name;fn;col).
/ Standard reducers (first last min max sum avg count) run in the C kernel `wj:
/ vectorised binary-search range probe + contiguous slice sweep.  Arbitrary agg
/ functions fall back to wjK (per-row K).  Result keeps the t-side `time column,
/ so it auto-renders HH:MM:SS.mmm.
wjcode:{$[x~first;0;x~last;1;x~min;2;x~max;3;x~sum;4;x~avg;5;x~count;6;x~{#x};6;-1]}
/ wjbndK: the original pure-K group-bounds path. Retained verbatim as the
/ fallback for anything `wjb declines (a quote table that is not contiguously
/ grouped, an unsupported key type, >16 key columns) so no input loses support.
wjbndK:{[g;t;q]gdi:=rows[g#+q];bas:*:'value gdi;len:#:'value gdi;ix:(!gdi)?rows[g#+t];(bas ix;(bas+len)ix)}
/ wjbnd: per-trade-row [base,end) slice into the grouped quote table.
/ The K path above builds one boxed row-tuple per quote row AND per trade row
/ (`rows` is `+.`) just to give `=` and `?` something to hash -- 3M throwaway
/ objects on a 1M x 2M join, measured at ~968ms. `wjb (src/a.c) walks the quote
/ side's run boundaries and probes once per trade row, allocating nothing
/ per row; it returns () if it cannot handle the input, and we fall back.
wjbnd:{[g;t;q]$[#g;[b:`wjb(value g#+q;value g#+t);$[#b;b;wjbndK[g;t;q]]];((#t)#0;(#t)#(#q))]}
wjK:{[m;w;c;t;q;aggs]$[&/(#t)=#:'w;::;`err"length"];c:c,();g:-1_c;tc:*|c;q:ajord[c;q];qd:+q;ub:{$[(@x)in`c`C;256!`i$x;x]};qt:qd tc;$[(`A~@qt)|(`A~@w 0)|(`A~@w 1)|(@qt)in qtv;[tjsame[qt;w 0];tjsame[qt;w 1];qt:tjnum qt;w:tjnum'w];::];qt:ub qt;w:$[`C=@qd tc;ub'w;w];qg:$[#g;=rows[g#+q];(,0)!,!#q];tg:$[#g;rows[g#+t];(#t)#0];res:{[m;qt;qg;tg;w;qd;aggs;i]gk:tg i;p:$[in[gk;!qg];qg gk;0#0];sel:$[#p;{[m;gt;p;lo;hi]s:$[^lo;0;m;0|$[(`F~@gt)|`f~@lo;-1++/~gt>lo;gt'lo];1+$[(`F~@gt)|`f~@lo;-1++/gt<lo;gt'lo-1]];p@s+!0|1+(gt'hi)-s}[m;qt p;p;w[0]i;w[1]i];0#0];{[qd;sel;a](a 1)(qd a 2)@sel}[qd;sel]'aggs}[m;qt;qg;tg;w;qd;aggs]'!#t;+(+t),(aggs[;0])!+res}
/ wj counts the quote in force at the window's start, as q's; wj1 only the quotes inside the window (digest #68)
wj:{[w;c;t;qa]wjm[1b;w;c;t;*qa;wja 1_qa]}   / q's form: (q;(f;c);..); (name;f;c) names the column
wja:{$[(1=#x)&`A~@**x;wja@*x;{$[3=#x;x;(x 1;x 0;x 1)]}'x]}   / (q;agg;..) or (q;aggs), an agg (f;c) or (name;f;c)
wj1:{[w;c;t;qa]wjm[0b;w;c;t;*qa;wja 1_qa]}
/ The kernel reads numbers: chars go to it as their codes (min/max back to chars), first/last of chars, symbols,
/ temporals or a generic column read the positions and index the column (an empty window: its null), and the other
/ reducers over a column that is not ints, floats or chars go to wjK, as K's own min/max/sum/avg on its items
wjm:{[m;w;c;t;q;aggs]c:c,();q:ajord[c;q];qd:+q;v:qd aggs[;2];k:@:'v;cs:wjcode'aggs[;1];p:(~k=`I)&~k=`F;cs:@[cs;&(1<cs)&(cs<6)&p&~k=`C;:;-1];$[|/cs<0;wjK[m;w;c;t;q;aggs];[b:wjbnd[-1_c;t;q];u:&(1<cs)&(cs<4)&`C=k;p:&(cs<2)&p;v:@[v;u;{256!`i$x}];r:`wj(qd@*|c;$[#p;@[v;p;:;(#p)#,!#q];v];cs;w 0;w 1;b 0;b 1;m);r:@[r;u;:;{[f;x]`c$@[x;&(x<0)|x>255;:;f]}'[(255 0)cs[u]-2;r u]];r:$[#p;@[r;p;:;{x@y}'[v p;r p]];r];+(+t),(aggs[;0])!r]]}

/ ---- qSQL-style select / group-by --------------------------------------------
qwhere:{[t;m]t@&m}
/ qselect: each aggregate's result is joined onto () so an ATOM becomes a
/ 1-row column. Without that, `select a:sum px, b:max sz from t` built the
/ dict `a`b!(210.0;6) and flipping it raised 'length -- the single-aggregate
/ case only appeared to work because the each-result happened to be a 1-item
/ list whose single item was the atom. (),x leaves genuine vectors untouched.
qselect:{[t;a]v:{[t;f]f t}[t]'value a;n:#t;$[(1<n)&&/n=#'v;+(!a)!v;[m:~isat'v;+(!a)!$[|/m;{[n;x]$[isat x;n#x;x]}[#v@*&m]'v;,:'v]]]}   / An atom beside a list is extended to it, as update does (digest #61); all atoms: one row
/ ---- raw-column grouping: the qSQL fast path --------------------------------
/ qby/xgroup/ij used to group with  =rows[cols#+t] .  rows:{+. x} flips the
/ column dict into ONE BOXED K OBJECT PER ROW, so a 10M-row group-by allocated
/ 10M transient objects in the refcounted heap and then grouped *those*: 7.9s of
/ the 8.4s a `select .. by .. from ..` took, against 87ms for the native vector
/ group-by over the same data.  Nothing about the query needed those tuples --
/ they existed only to be hashed and discarded.  The helpers below hand the RAW
/ column vectors straight to the C kernel's vector `=` (group), `?` (find) and
/ `@` (index) primitives instead.
/ qenc: fold a list of columns into ONE dense integer key per row, rank-encoding
/ each column (`?x` distinct, `u?x` find) and mixing radix-style.  Distinct
/ tuples get distinct codes, so `=` over the result groups EXACTLY as grouping
/ the tuples would -- without ever materialising a tuple.
qenc:{[c]{[a;v]u:?v;(a*#u)+u?v}/[(#*c)#0;c]}
/ qcard: product of per-column cardinalities as a float, so the radix mix can be
/ checked against the exactly-representable integer range; past 2^53 we fall
/ back to the old boxed-row path rather than risk a collision.
qcard:{[c]{x*y}/[1.0;{1.0*#?x}'c]}
qEXACT:9007199254740992.0
/ qgrp[t;b] -> (key-value columns;group row-index vectors).  Key order is
/ first-appearance, identical to the =rows[...] this replaces.  Key VALUES come
/ from indexing the raw columns with each group's first row (`*:'`) -- one
/ gather per by-column, instead of a flip over every row in the table.
qgrp:{[t;b]d:+t;bc:d b;g:$[1=#b;=*bc;qcard[bc]<qEXACT;=qenc bc;=rows[b#+t]];iv:value g;(bc@\:*:'iv;iv)}
qks:{[r]$[iskeyed r;[k:!r;o:`xs(. +k;0b);o:$[#o;o;<k];k:+k@o;c:1#!k;(+k,c!`sa'k c)!(. r)@o];r]}   / a grouped result in key order, as q gives it: xkey[k;xasc[k;unkey r]] without the flips, both halves cut by one order, the first key `s as xasc sets it
qby:{[t;b;a]b:b,();r:qgrp[t;b];kt:+b!r 0;iv:r 1;subs:atr[t]'iv;vt:+(!a)!{[t;subs;f]$[#subs;f'subs;qby0[f;0#t]]}[t;subs]'value a;qks kt!vt}
qby0:{[f;e]g:{[f;e]r:.[f;,e;{`qby0err}];$[`qby0err~r;();(@r)in`i`f`c`s,`d`t`n`h`j`y`e;0#,r;()]}[f];r:g e;$[r~g@+{$[(`A=@x)&~#x;0#0.0;x]}'+e;r;()]}   / no groups: a column typed by its aggregate's result (q); a plain column stays ()
/ An empty temporal column is a general list with no type left (`max` of it is -0W, an int): a type that changes when such columns are floats instead came from them, so the column stays ()
xgroup:{[k;t]k:k,();r:qgrp[t;k];kt:+k!r 0;vc:except[cols t;k];kt!+vc!{[t;iv;c]((+t)c)@/:iv}[t;r 1]'vc}   / Keyed by k, as q
ungroup:{[x]t:unkey x;d:+t;v:value d;m:{`A=@x}'v;cnt:#:'*v@&m;+(!d)!{[cnt;m;c]$[m;raze c;raze cnt#'c]}[cnt]'[m;v]}
/ fbymc: is g a PER-COLUMN group spec -- (sym;ex) rather than one vector?  q lets
/ `fby` group on several columns, and `=` on such a list groups the COLUMNS, not
/ the rows, so it silently returned one value per column instead of one per row.
/ A table group spec ((]s;e)) was always fine: #t is already its row count.
/ Only flip when the shape says so -- #g is the column count and #*g the row
/ count -- so an ordinary group vector, and a general list that really does have
/ one item per datum, are both left exactly as they were.
fbymc:{[g;d]$[~`A~@g;0;0=#g;0;(#g)=#d;0;(#d)=#*g]}
fby:{[fc;g]f:fc 0;d:fc 1;g:$[fbymc[g;d];+g;g];gi:=g;iv:value gi;agg:{[f;d;i]f d@i}[f;d]'iv;@[(#g)#*agg;raze iv;:;raze(#:'iv)#'agg]}

/ ---- strings ---------------------------------------------------------------
lower:{$[`S~@x;[u:?x;(`$lower@$u)@u?x];`s~@x;`$lower@$x;_x]}   / a symbol too, as q (a list by its distinct names)
upper:{$[`S~@x;[u:?x;(`$upper@$u)@u?x];`s~@x;`$upper@$x;[c:0+x;`c$c-32*(c>96)&c<123]]}
ltrim:{$[`A~@x;ltrim'x;(+/&\x=" ")_x]}
rtrim:{$[`A~@x;rtrim'x;(0-+/&\|x=" ")_x]}
trim:{ltrim rtrim x}
/ ss: string-search, s for p, -> match-start positions (empty if none/p longer than s).
/ Guarded explicitly for (#s)<#p: without this, "!1+(#s)-#p" is "!0" (0 candidate
/ starts), "each" over it correctly gives the generic empty list (), but "&" (where)
/ applied to a literal, untyped empty list () mishandles it -- a real bug in the C
/ `whr` kernel's generic-list branch (src/v.c's X1(whr,...), RA case), which is
/ designed for nested/grouped input and returns a spurious 1-element ",!0" instead
/ of a clean empty "!0" when x is simply an empty () rather than a nested list. That
/ single wrong value then propagates through qsql.k's qsplit/sel/exq/upd/del (every
/ one of them calls ss on whatever's left after stripping the leading keyword, and
/ "select from t"/"exec ... from t" with no where/by clause is exactly the case
/ where the remaining separator being searched for, like " where ", is longer than
/ what's left) -- so this one-line ss fix is what actually fixes "select from t"
/ and friends. See docs/MISSING.md for the underlying whr bug, tracked separately.
ss:{[s;p]p:(),p;m:#p;$[(m=0)|(#s)<m;!0;[i:&s=*p;i:i@&(#s)>i+m-1;i:{[s;p;i;k]i@&s[i+k]=p k}[s;p]/[i;1_!m];$[(m>1)&1<#i;$[|/m>(1_i)-(-1_i);ssn[i;m];i];i]]]}   / non-overlapping starts left to right, as q; p may be one char
ssn:{[i;m]r:!0;l:0-m;j:0;do[#i;$[~i[j]<l+m;[r,:i j;l:i j];::];j+:1];r}
ssr:{[s;f;t]t/f\s}
sv:{$[x~`;`$$[":"=**$*y;"/";"."]/$y;x/y]}   / ` sv `a`b is `a.b, ` sv `:d`f `:d/f, as q
vs:{$[x~`;$[":"=*s:$y;[i:*|&s="/";`$(i#s;(i+1)_s)];`$"."\s];(`C=@y)&0=#y;,y;x\y]}   / x vs "" is one empty field, as q; ` vs `a.b.c is `a`b`c
lk1:{[s;p]$[~#p;~#s;"*"=*p;$[#s;lk1[s;1_p]|lk1[1_s;p];lk1[s;1_p]];~#s;0;("?"=*p)|(*p)=*s;lk1[1_s;1_p];0]}
like:{[x;p]$[`C=@x;`lk(x;p);`s=@x;`lk($x;p);`S=@x;[u:?x;(`lk($u;p))@u?x];`m=@x;(!x)!like[. x;p];`lk(x;p)]}   / q's like in C (`lk, src/a.c): * ? and [ ] classes (#83 Q12); symbols match by name, each distinct name once; a dict's values, as q

/ ---- temporal : time-of-day held as milliseconds since midnight (like q time)
/ q's  time.minute / time.hh / time.ss  become  minute t / hh t / ss t  in Amber.
hms:{[h;m;s]1000*s+(60*m)+3600*h}                  / build a time from h m s
/ amber 2.2: the accessors do arithmetic, so they needed the NUMERIC storage.
/ A time literal has type `t, which means `hh 09:30:00.000` -- the obvious thing
/ to type, and the spelling every example uses -- raised, while `hh 34200000`
/ on the identical value worked. tnum0 coerces a temporal tag to its storage
/ and leaves everything else exactly as it was, so both spellings now work.
/ Deliberately NOT the nanosecond tags (`p timestamp, `n timespan): `i$ would
/ truncate them, and a silently wrong hour is worse than an error. There is no
/ `j$ cast in this dialect -- it raises -- so there is nothing wider to use.
/ (`u and `v are Amber's verb types, not q's minute and second; Amber has no typed list of times or dates.) A general list
/ of times, as a strand of times is (01:00:00.000 02:30:00.000), or of dates, takes `i$ too, and one that holds lists or dicts
/ of them goes item by item, a dict by its values, if all the atoms in it are of one kind, times or dates (tnumk finds their
/ types); an empty one is !0; one that mixes kinds, or times and ints, at any depth stays as it was.
tnumk:{$[`m~@x;tnumk@.x;`A~@x;[t:@'x;i:t in`A`m;?(?t@&~i),$[|/i;,/tnumk'x@&i;0#`]];,@x]}   / into general lists and dicts only: no list per atom
tnumc:{$[`m~@x;(!x)!tnumc@.x;`A~@x;$[&/(@'x)in`t`d;`i$x;tnumc'x];`i$x]}
tnum0:{$[|/`t`d`T`D=@x;`i$x;~|/`A`m=@x;x;~#x;$[`A~@x;!0;x];[k:tnumk x;$[(1=#k)&&/k in`t`d`T`D;tnumc x;x]]]}
/ hh mm sec: as q's `hh$ `mm$ `ss$, a negative time keeps its sign (hh -1, mm -30 for -01:30:00.000): tpart takes the units
/ of u ms and their remainder by m, both toward zero; a null stays null. hh mm sec of a time, an int or an int vector take `hh
/ `mm `sec (src/w.c), one pass in C, before anything else; of a float or a float list none below 0 the floor as before (the same there, in fewer passes).
tpart:{[u;m;x]((0;0N)@^x)+(1-2*x<0)*m!_(x|-x)%u}   / nulls by indexing (0 or 0N in x's shape) and +, so a list of lists or a dict of them too
hh:{$[(@x)in`h`j`e`H`J`E;hh qcv["t";x];`T~@x;`hh@`i$x;|/`t`i`I=@x;`hh x;[x:tnum0 x;$[|/`i`I=@x;`hh x;tpart[3600000;24;x]]]]}   / hour of day      (q time.hh)
mm:{$[(@x)in`h`j`e`H`J`E;mm qcv["t";x];`T~@x;`mm@`i$x;|/`t`i`I=@x;`mm x;[x:tnum0 x;$[|/`i`I=@x;`mm x;$[|/`f`F=@x;&/~x<0;0];60!_x%60000;tpart[60000;60;x]]]]}   / minute of hour   (q time.mm)
sec:{$[(@x)in`h`j`e`H`J`E;sec qcv["t";x];`T~@x;`sec@`i$x;|/`t`i`I=@x;`sec x;[x:tnum0 x;$[|/`i`I=@x;`sec x;$[|/`f`F=@x;&/~x<0;0];60!_x%1000;tpart[1000;60;x]]]]}    / second of minute (q time.ss; ss=string-search)
milli:{1000!tnum0 x}                               / millisecond      (q time.ms)
minute:{_((tnum0 x)%60000)}                        / minutes since midnight (q time.minute)
second:{_((tnum0 x)%1000)}                         / seconds since midnight (q time.second)
z2:{-2$"0",$x}
z3:{-3$"00",$x}
stime1:{$[^x;"0N";x<0;"-",stime1[-x];[t:tnum0 x;h:$_t%3600000;($[1=#h;"0",h;h]),":",(z2 mm t),":",(z2 sec t),".",z3 1000!t]]}   / a negative time is "-" and its size, as in q; every digit of the hours (q prints ** past 99), so the text reads back as the same time; tnum0 once
stime:{$[`i~@x;stime1 x;[x:tnum0 x;$[|/(@x)=`i`j;stime1 x;stime1'x]]]} / time -> "HH:MM:SS.mmm" (HHH past 99 hours); an int (as $ of a time gives it) at once
ptime:{`i$"T"$x}                                  / "HH:MM:SS.mmm" -> ms, as "T"$ reads it ("-" for a negative time; text that is not a time 'parse)
bar:{[w;u;t]xbar[$[(^w)|^u;0N;w*u];t]}                        / w u-unit bars: bar[5;60000;t] = 5-min bars(ms)
minbar:{[w;t]60000*xbar[w;minute t]}               / w-minute bar as a time (ms)
tsym:{[t;c]+@[+t;c,();stime]}                      / render time cols c of table t as HH:MM:SS strings
/ gentq (trade/quote generator) lives in fin.k, which loads after amber.k.

/ ---- table visualization (q-style grids) -----------------------------------
amcells:{$[`A=@x;{$[`C=@x;x;`k x]}'x;$x]}
/ temporal columns auto-render (no tsym): a column whose NAME is in TCOLS/DCOLS and
/ whose type is integer prints as HH:MM:SS.mmm / YYYY.MM.DD.  Name-based, so it survives
/ every table op (select/aj/group-by/sort keep column names).  Set TCOLS:0#` to disable.
TCOLS:`time`ts`t                                   / time-of-day columns  (ms since midnight)  -> HH:MM:SS.mmm
DCOLS:,`date                                       / date columns (days, temporal.k epoch)     -> YYYY.MM.DD
tnum:{in[@x;`I`L`i`j`l`H`G]}                        / integer-typed column?
tcell:{[nm;col]$[in[nm;TCOLS]&tnum col;stime col;in[nm;DCOLS]&tnum col;dstr'col;(~^PREC)&|/`f`F`e=@col;$round[PREC;col];amcells col]}
/ ---- ANSI syntax highlighting (subtle, dark-terminal) -----------------------
/ Colour is applied AFTER width padding (ANSI is zero visual width); vlen strips
/ ANSI before every width/underline computation so grids stay aligned.  COLOR:0 off.
COLOR:1                                            / master toggle
CSI:(`c$27),"["                                    / ANSI control sequence introducer
RST:CSI,"0m"                                       / reset
/ amber 2.0.0: warm truecolour palette matching the REPL's amber theme (accent
/ #FFB020, muted #968E82) instead of a cool 256-colour rainbow -- symbols read as
/ the amber accent, the header as a warm white, numbers/floats as golds, and
/ null/separators as faint warm grey.  Truecolour terminals get the exact hues;
/ others fall back to the nearest cell.
CT:`num`sym`str`time`null`hdr`bool`flt`sep!("38;2;235;205;140";"38;2;255;176;0";"38;2;170;185;135";"38;2;200;165;185";"38;2;120;114;104";"1;38;2;245;238;226";"38;2;225;150;120";"38;2;220;185;110";"38;2;90;85;78")  / by value type
PAL:("38;2;255;176;0";"38;2;210;158;120";"38;2;220;170;110";"38;2;200;150;170";"38;2;185;180;130";"38;2;225;150;120";"38;2;205;180;120";"38;2;230;200;140";"38;2;185;165;140";"38;2;200;180;120";"38;2;210;160;150";"38;2;190;180;140";"38;2;235;190;150";"38;2;205;172;150")  / muted warm per-column cycle (all warm; no cool/bluish tones)
NULLS:("0N";"0n";"0w";"-0w";"0Nn";,"`")            / null sentinels rendered faint grey (empty cell too)
PREC:7                                             / float precision (decimals) in grids; PREC:0N = full precision
comma:{$[4>#x;x;(comma -3_x),",",-3#x]}            / thousands separators on a digit string
vstrip:{p:((`c$27))\x;,/(1#p),{(1+x?"m")_x}'1_p}   / drop ANSI escape sequences
/ visible (printed) width: ANSI sequences removed, then UTF-8 CODE POINTS
/ counted rather than bytes.  #vstrip counted bytes, so any cell holding a
/ non-ASCII character made the grid's borders too long by two bytes per
/ character -- a box-drawing glyph is three bytes and a `sym with an accent two.
/ A continuation byte is 0x80..0xBF, which as a signed char is -128..-65, so
/ everything that is NOT a continuation byte starts exactly one code point.
/ (Double-width CJK and emoji still count as one column here; the terminal
/ layer in src/ln.c is what knows their real width.)
vlen:{+/~(0+vstrip x)<-64}                          / visible (printed) width
cwrap:{[c;s]$[COLOR&#c;(CSI,c,"m"),s,RST;s]}        / wrap s in SGR code c
atcol:{$[`b=@x;CT`bool;|/`f`F`e=@x;CT`flt;|/`i`I`j`l`L`h`H`G=@x;CT`num;|/`s`S=@x;CT`sym;|/`c`C=@x;CT`str;""]}  / value type -> colour
palN:{PAL@(#PAL)!x}                                 / n-th column colour (cycles the palette)
isnul:{t:x^" ";$[#t;|/t~/:NULLS;1]}                 / null token? (empty/blank cell counts)
ccell:{[cc;s]cwrap[$[isnul s;CT`null;cc];s]}        / colour a padded cell (null override)
trt:{[nm;col]$[(in[nm;TCOLS])|in[nm;DCOLS];1;|/`i`I`j`l`L`h`H`G`f`F`e=@col]}  / right-align numeric/temporal cols
amblk:{[t;c]cl:{[t;x](+t)x}[t]'c;sc:tcell'[c;cl];h:$c;w:(#:'h)|{$[#x;|/#:'x;0]}'sc;cc:palN'!#c;rt:trt'[c;cl];pc:{[w;h;sc;cc;rt;i]sw:$[rt i;neg w i;w i];(,cwrap[CT`hdr;sw$h i]),ccell[cc i]'sw$'sc i}[w;h;sc;cc;rt]'!#c;+pc}
CROWS:20                                           / Q-style: show first CROWS rows of a grid then "..";  set CROWS:n to change
nrows:{#*.+x}                                      / row count of a table
captab:{c:cols x;+c!(CROWS#)'(+x)c}                / first CROWS rows (caps BEFORE formatting, so huge tables render instantly)
aftr:{[nr;nc]cwrap[CT`null;"[",(comma($nr))," rows x ",($nc)," cols]"]}  / dimmed size footer
/ ---- Unicode table border modes (\grid clean|rounded|sharp|heavy) -----------
GRID:`rounded                                      / border mode (default rounded box); \grid sets it (clean|rounded|sharp|heavy)
/ each entry: (horiz;vert;tl;tmid;tr;lmid;mid;rmid;bl;bmid;br)
GB:`rounded`sharp`heavy!(("─";"│";"╭";"┬";"╮";"├";"┼";"┤";"╰";"┴";"╯");("─";"│";"┌";"┬";"┐";"├";"┼";"┤";"└";"┴";"┘");("━";"┃";"┏";"┳";"┓";"┣";"╋";"┫";"┗";"┻";"┛"))
brep:{,/x#,y}                                       / repeat a (multi-byte) char x times
/ box render: W=visible col widths, rows=(header;data..) of coloured padded cells, tr=truncated?
box:{[W;rows;g;tr]G:GB g;segs:{,/(x+2)#,y}[;G 0]'W;hl:{[a;m;b;s]cwrap[CT`sep;a,(m/s),b]};vb:cwrap[CT`sep;G 1];mkrow:{[vb;cs]vb,(vb/{" ",x," "}'cs),vb}[vb];body:mkrow'1_rows;body:$[tr;body,,mkrow({[w]cwrap[CT`sep;w$".."]}'W);body];(hl[G 2;G 3;G 4;segs];mkrow(*rows);hl[G 5;G 6;G 7;segs]),body,,hl[G 8;G 9;G 10;segs]}
AMCUT:0
amtw:{v:$[AMCUT;.[{`bi 0};,0;!0];!0];$[(7<#v)&0<v 6;v 6;0]}   / the terminal's width when AMCUT (a serving console), else 0: the full REPL clips and pans wide tables itself
amfmtc:{AMCUT::1;r:.[amfmt;,x;{AMCUT::0;`err x}];AMCUT::0;r}   / amfmt, a table cut to the terminal's width (out, src/s.c)
amcut:{[rows]tw:amtw[];w:{vlen x}'*rows;k:1|+/(+\w+3)<tw-4;$[(0<tw)&k<#w;{x,,".."}'k#'rows;rows]}   / 2.9.0: the columns that fit the terminal and a .. column, as q (a wide table wrapped every line)
amtab:{[t]nr:nrows t;tr:CROWS<nr;u:$[tr;captab t;t];rows:amcut amblk[u;cols u];b:$[GRID~`clean;[lns:{" "/x}'rows;l:(1#lns),(,cwrap[CT`sep;(vlen(*lns))#"-"]),1_lns;$[tr;l,,"..";l]];box[{vlen x}'(*rows);rows;GRID;tr]];b,,aftr[nr;#cols t]}
amkeyed:{[kt]t:unkey kt;nr:nrows t;tr:CROWS<nr;t:$[tr;captab t;t];kc:keys kt;vc:except[cols t;kc];kb:amblk[t;kc];vb2:amblk[t;vc];b:$[GRID~`clean;[kr:{" "/x}'kb;vr:{" "/x}'vb2;lns:(kr,\:"| "),'vr;l:(1#lns),(,cwrap[CT`sep;(vlen(*lns))#"-"]),1_lns;$[tr;l,,"..";l]];[rows:amcut kb,'vb2;box[{vlen x}'(*rows);rows;GRID;tr]]];b,,aftr[nr;#cols kt]}
amdict:{[d]tr:CROWS<#!d;kk:$[tr;CROWS#!d;!d];vv:$[tr;CROWS#value d;value d];ks:$kk;vs:`k'vv;kw:|/#:'ks;b:{[kw;ks;vs;vv;i](cwrap[palN i;kw$ks i]),"| ",ccell[atcol vv@i;vs i]}[kw;ks;vs;vv]'!#ks;$[tr;b,,"..";b]}
amfmt:{$[iskeyed x;amkeyed x;`M=@x;amtab x;`m=@x;amdict x;`k x]}
show:{`0:amfmt x;}

repl.amfmt:amfmt

/ ---- q compatibility (2.8.0) --------------------------------------------------
/ q's casts by name or char that $ does not take itself (src/c.c sends them here): "J"$ "F"$ "S"$ "B"$ parse text,
/ `long$ `float$ `date$ .. cast, `year$ `mm$ `dd$ `hh$ `uu$ `ss$ `week$ take a part. Amber has no datetime or guid
/ type: those are 'nyi. 2.9.0: minutes, seconds, months and timespans cast as q's (qclk: a time of day or a span to another,
/ through ns, floored; a timestamp gives its time of day), a null to the type's null
qtn:`boolean`byte`short`int`long`real`float`char`symbol`timestamp`month`date`datetime`timespan`minute`second`time`guid!"bxhijefcspmdznuvtg"
qcst:{[t;y]$[`c~@t;qcc[t;y];" "~c:qtn t;qcp[t;y];qcc[c;y]]}
qcc:{[c;y]$[c="*";y;c<"a";qcpa[c;y];(`A~@y)&0=#y;$[c in"bxhij";!0;c in"ef";0#0.0;c="c";"";c="s";0#`;c in"dtpuvmn";0#,qtmk[qck c;0N];y];`A~@y;qcc[c]'y;`m~@y;(!y)!qcc[c;. y];qcv[c;y]]}
qcpa:{[c;y]$[~(@y)in`C`c`A;`err"type";c in"JIH";`I$y;c in"FE";`F$y;c="S";`$y;c in"DTP";$[`A~@y;c$'y;`err"type"];`c~@y;qcpa[c;,y];`A~@y;qcpa[c]'y;c="B";$[#y;(*y)in"1tTyY";0];`err"nyi"]}
qcv:{[c;y]k:@y;$[k in qtv;$[c in"bxhijef";qcv0[c;qlo k;y];qcvl[c;y]];qcv0[c;k;y]]}   / a temporal list (2.9.0): the number casts whole, the rest by qcvl
qcvl:{[c;y]k:qlo@@y;$[(qck c)~k;y;(c="d")&k~`n;[v:`i$y;`mkd@[idiv[v;86400000000000];&^v;:;0N]];(c="p")&k~`d;[v:`i$y;`mkp@[86400000000000*v;&^v;:;0N]];qcv[c]'y]}   / its own kind; a timestamp's date and a date's timestamp whole; else item by item
qcv0:{[c;k;y]$[c="b";~0=$[k in`d`t`n`h`j`y`e;`i$y;y];c in"xhij";$[k in`f`F;rnd0 y;k in`c`C`d`t`n`h`j`y`e;`i$y;k in`i`I;y;`err"type"];c in"ef";$[k in`f`F;y;k in`i`I;`f$y;k in`c`C`d`t`n`h`j`y`e;`f$`i$y;`err"type"];c="c";$[k in`c`C;y;k in`i`I;`c$y;`err"type"];c="s";$[k in`s`S;y;k in`c`C;`$y;`err"type"];c="d";$[k~`d;y;k~`n;`mkd idiv[`i$y;86400000000000];k~`y;qmod y;k~`i;`mkd y;k~`I;`mkd'y;`err"type"];c="p";$[k~`n;y;k~`d;$[^y;`mkp 0N;`mkp 86400000000000*`i$y];k~`y;qcv[c;qmod y];k~`i;`mkp y;k~`I;`mkp'y;`err"type"];c="m";$[k~`y;y;k in`d`n;qdmo y;k~`i;`mkm y;k~`I;`mkm'y;`err"type"];c in"tnuv";$[k in`t`n`h`j`e;qclk[c;k;y];k~`i;qtmk[qck c;y];k~`I;qtmk[qck c]'y;`err"type"];`err"nyi"]}
qck:"tnuvdpm"!`t`e`h`j`d`n`y   / q's cast char to Amber's temporal letter
qclk:{[c;k;y]v:`i$y;$[^v;qtmk[qck c;0N];[n:$[k~`t;v*1000000;k~`h;v*60000000000;k~`j;v*1000000000;k~`e;v;v-86400000000000*idiv[v;86400000000000]];qtmk[qck c;idiv[n;$[c="t";1000000;c="u";60000000000;c="v";1000000000;1]]]]]}
qmod:{`mod x}   / a month's first day (src/f.c)
qdmo:{`dmo x}   / a date's or a timestamp's month (src/f.c)
qcp:{[t;y]y:$[(@y)in`y`Y;qmod y;(@y)in`h`j`e`H`J`E;qcv["t";y];y];k:@y;k:$[k in qtv;qlo k;k];$[`A~@y;qcp[t]'y;t~`year;year y;t~`mm;$[k~`t;tmm y;k~`n;month y;month y];t~`dd;day y;t~`hh;$[k~`n;thh`mkt tsms`i$y;thh y];t~`uu;$[k~`n;tmm`mkt tsms`i$y;tmm y];t~`ss;$[k~`n;tss`mkt tsms`i$y;tss y];t~`week;[d:$[k~`n;tsdate`i$y;`i$y];`mkd d-7!d+5];`err"domain"]}
md5:{`md5 x}                                    / its 16 bytes, as q (a char vector: Amber has no byte type)
avgs:{(sums x)%sums@~^x}                         / running mean, nulls skipped, as q
cut:{$[isat x;(x*!-_-(#y)%x)_y;x_y]}            / n cut y: pieces of n; a list of starts cuts there, as q
bin:{$[(@x)in qtv;(`i$x)'`i$y;(`A~@x)&#x;$[(@*x)in`d`t`n`h`j`y`e;(`i$x)'`i$y;x'y];x'y]}                                       / the last index of sorted x at or below y, -1 if none (the C bin, k's x'y)
binr:{(#x)-1+(|-x)'-y}                          / the first index of sorted x at or above y, as q
inv:{`minv x}                                   / a square matrix's inverse (Gauss-Jordan, partial pivots; src/w.c), as q
fkeys:{(0#`)!0#`}                               / Amber tables have no foreign keys
xcol:{[n;t]$[iskeyed t;xkey[(#keys t)#n,(#n)_keys t;xcol[n;unkey t]];[c:cols t;+(n,(#n)_c)!. +t]]}   / renames the first #n columns, as q
upsert:{[t;r]$[`s~@t;$[":"~*$t;hdb.app[t;r];[.[t;();:;upsert[. t;r]];t]];iskeyed t;qupk[t;qukt[t;r]];insert[t;r]]}
qupk:{[t;r]k:keys t;$[(1=#k)&(k~keys r)&(cols t)~cols r;[c:*k;i:(t0:!t)[c]?(r0:!r)c;f:&i<#t0 c;n:&i=#t0 c;v:.t;w:.r;(+(,c)!,(t0 c),(r0 c)n)!+(!+v)!{[i;f;n;a;b]@[a;i f;:;b f],b n}[i;f;n]'[. +v;. +w]];t,r]}   / one key column: r's rows found by it, replaced, and the new ones added; else t,r   / a keyed table's rows by key, replaced or added; else appended, as q
qukt:{[t;r]$[iskeyed r;r;`M~@r;xkey[keys t;r];`m~@r;xkey[keys t;+(!r)!,'. r];xkey[keys t;+(cols t)!,'r]]}
tables:{d:. 0#`;k:!d;v:. d;asc k@&(~"."in'$k)&{$[(`M~@x)|iskeyed x;1;`m~@x;in[`amberpt;!x];0]}'v}   / the global tables' names, as q (. 0#` is every global) (2.9.0: a partitioned one too)
