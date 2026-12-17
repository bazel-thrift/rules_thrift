#!/usr/bin/env sh
set -eu

GEN=""
OUT=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --gen)
      GEN="$2"
      shift 2
      ;;
    -out)
      OUT="$2"
      shift 2
      ;;
    -I)
      shift 2
      ;;
    *)
      shift 1
      ;;
  esac
done

mkdir -p "$OUT/synth/greeting"
case "$GEN" in
  synth_pyi|synth_pyi:*)
    : > "$OUT/synth/__init__.pyi"
    printf "from . import ttypes as ttypes\n" > "$OUT/synth/greeting/__init__.pyi"
    cat > "$OUT/synth/greeting/ttypes.pyi" <<'EOF'
class Greeting:
    message: str
    def __init__(self, message: str = ...) -> None: ...
EOF
    ;;
  synth_py|synth_py:*)
    : > "$OUT/synth/__init__.py"
    printf "__all__ = ['ttypes']\n" > "$OUT/synth/greeting/__init__.py"
    cat > "$OUT/synth/greeting/ttypes.py" <<'EOF'
class Greeting:
    def __init__(self, message="hello"):
        self.message = message
EOF
    ;;
  *)
    echo "unexpected generator: $GEN" >&2
    exit 1
    ;;
esac
