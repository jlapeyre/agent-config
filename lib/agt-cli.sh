# shellcheck shell=bash
# Shared command-line handling for the bin/agt* scripts. Source it, do not run it.
#
# Each script defines usage(), which prints its full help to stdout. The help starts with the
# synopsis ("usage: ..." plus any continuation lines), then a blank line. On a usage error,
# agt_misuse prints only that synopsis and a pointer to --help, on stderr, and exits 2.
#
# Option loop: getopts in silent mode (leading ':') with '-:', so that --help and unknown long
# options reach the loop as option '-' with the name in OPTARG:
#   while getopts ':t:h-:' o; do case $o in
#     t) timeout=$OPTARG ;;
#     h) usage; exit 0 ;;
#     *) agt_other_opt "$o" ;;   # --help, unknown options, missing option arguments
#   esac; done

AGT_PROG=${0##*/}

agt_misuse() { # [MESSAGE]: print MESSAGE, the synopsis and a --help hint to stderr; exit 2
  [ $# -eq 0 ] || echo "$AGT_PROG: $*" >&2
  usage | sed '/^$/,$d' >&2
  echo "Try '$AGT_PROG --help' for more information." >&2
  exit 2
}

agt_other_opt() { # OPT: handle a getopts result the loop did not match (uses OPTARG)
  case $1 in
    -) case $OPTARG in
         help) usage; exit 0 ;;
         *) agt_misuse "unknown option --$OPTARG" ;;
       esac ;;
    :) agt_misuse "option -$OPTARG needs an argument" ;;
    *) agt_misuse "unknown option -$OPTARG" ;;
  esac
}

# Leading zeros are refused, not stripped: bash arithmetic reads 010 as octal 8 and fails on 08.
agt_need_int() { # OPTION VALUE: usage error unless VALUE is a whole number (0, 1, 2, ...)
  case $2 in
    '' | *[!0-9]*) agt_misuse "$1 needs a whole number, not '$2'" ;;
    0?*) agt_misuse "$1 needs a whole number without leading zeros, not '$2'" ;;
  esac
}

agt_need_pos() { # OPTION VALUE: usage error unless VALUE is a whole number >= 1
  agt_need_int "$1" "$2"
  [ "$2" != 0 ] || agt_misuse "$1 needs a whole number of at least 1, not '$2'"
}

agt_need_num() { # OPTION VALUE: usage error unless VALUE is a number >= 0 (fractions allowed)
  [[ $2 =~ ^([0-9]+\.?[0-9]*|\.[0-9]+)$ ]] || agt_misuse "$1 needs a number, not '$2'"
}
