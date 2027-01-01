one() { echo "== $*"; perl -e 'alarm 40; exec @ARGV' ./t "$@" 2>/dev/null; echo "rc=$?"; }
one constants
for k in yes no noyes yesyes family twice wrongfamily; do one $k; done
one family -1 mandName
one wrongfamily -1 mandName
one wrongfamily -1 mandFamily
for s in 0 7; do one yesyes $s; one twice $s; done
one noyes 0
