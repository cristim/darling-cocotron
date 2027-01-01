# one case per process, 40 s each
one() { echo "== $*"; perl -e 'alarm 40; exec @ARGV' ./t "$@" 2>/dev/null; echo "rc=$?"; }
one constants
for k in yes no yesno noyes yesyes nono family empty twice wrongfamily; do one $k; done
one null
one yes -1 mandName
one family -1 mandName
one wrongfamily -1 mandName
one wrongfamily -1 mandFamily
one yes -1 mandFamily
one yes -1 background
one yes -1 nohandler
for s in 0 1 7 8; do one yes $s; one no $s; one yesno $s; done
for s in 2 3 4 5 6; do one no $s; done
