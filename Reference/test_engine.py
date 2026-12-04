import sys
from engine import (parse, evaluate, tokenize, Sheet, Row, Value, EvalError,
                    LENGTH, SCALAR, BOOL, format_inches, format_metric, display,
                    MM_PER_IN, UNITS)

fails = []
def check(name, got, want, tol=1e-6):
    ok = (abs(got - want) <= tol) if isinstance(want, (int, float)) and isinstance(got, (int, float)) else (got == want)
    print(f"{'ok  ' if ok else 'FAIL'}  {name}: got {got!r}" + ("" if ok else f" want {want!r}"))
    if not ok: fails.append(name)

def err(name, src, resolve=lambda n: None, working="cm"):
    try:
        evaluate(parse(src), resolve, UNITS[working])
        print(f"FAIL  {name}: expected an error, got a value"); fails.append(name)
    except EvalError as e:
        print(f"ok    {name}: refused -> {e}")

def ev(src, vars=None, working="cm"):
    vars = vars or {}
    return evaluate(parse(src), lambda n: vars.get(n), UNITS[working])

print("== unit coercion: bare numbers are scalars in * and /, lengths in + and - ==")
V = {"chest": Value(LENGTH, 960.0)}            # 96 cm
check("chest/8 + 10.5 -> mm", ev("chest/8 + 10.5", V).n, 225.0)
check("  ...is a length",     ev("chest/8 + 10.5", V).kind, LENGTH)
check("chest/4 - 1.5 -> mm",  ev("chest/4 - 1.5", V).n, 225.0)
check("chest/2 -> mm",        ev("chest/2", V).n, 480.0)
check("2*chest -> mm",        ev("2*chest", V).n, 1920.0)
check("plain arithmetic",     ev("3 + 4*2").n, 11.0)
check("plain stays scalar",   ev("3 + 4*2").kind, SCALAR)

print("\n== dimensional rules ==")
check("length/length -> scalar", ev("chest/chest", V).kind, SCALAR)
check("length/length value",     ev("chest/chest", V).n, 1.0)
err ("length*length refused",    "chest*chest", lambda n: V.get(n))
err ("scalar/length refused",    "8/chest",     lambda n: V.get(n))
err ("length^2 refused",         "chest^2",     lambda n: V.get(n))

print("\n== explicit units ==")
check("96cm -> mm",        ev("96cm").n, 960.0)
check("2in -> mm",         ev("2in").n, 50.8)
check('2" -> mm',          ev('2"').n, 50.8)
check("5mm -> mm",         ev("5mm").n, 5.0)
check("1m -> mm",          ev("1m").n, 1000.0)
check("mixed cm + in",     ev("10cm + 1in").n, 125.4)
check("working unit = in", ev("chest/8 + 1", V, working="in").n, 145.4)

print("\n== fractional inch literals ==")
check('1 1/2" -> mm', ev('1 1/2"').n, 38.1)
check('1-1/2" -> mm', ev('1-1/2"').n, 38.1)
check('3/8"  -> mm',  ev('3/8"').n, 9.525)
check('1/2"  -> mm',  ev('1/2"').n, 12.7)
check("bare 1 1/2",   ev("1 1/2").n, 1.5)

print("\n== the ambiguity that bit the tokenizer ==")
check("bust/2 - 1/4in stays a subtraction", ev("bust/2 - 1/4in", {"bust": Value(LENGTH, 1000.0)}).n, 500.0 - 6.35)
check("96 / 8 is division",                 ev("96 / 8").n, 12.0)
check("chest/8 is division",                ev("chest/8", V).n, 120.0)
check("unit does not eat identifier",       ev("2*min(4,9)").n, 8.0)

print("\n== functions ==")
check("round8 of 10.1cm", ev("round8(10.1cm)").n, round(101.0/MM_PER_IN*8)/8*MM_PER_IN)
check("round8 snaps to 1/8 in", round(ev("round8(10.1cm)").n / MM_PER_IN * 8) % 1, 0.0)
check("round16 finer",    ev("round16(1.03in)").n, round(1.03*16)/16*MM_PER_IN)
check("if true branch",   ev("if(chest > 90cm, 10cm, 20cm)", V).n, 100.0)
check("if false branch",  ev("if(chest < 90cm, 10cm, 20cm)", V).n, 200.0)
check("nested if",        ev("if(chest>100cm, 1cm, if(chest>90cm, 2cm, 3cm))", V).n, 20.0)
check("min mixed kinds",  ev("min(chest, 100)", V).n, 960.0)
check("max",              ev("max(2cm, 3cm)").n, 30.0)
check("abs",              ev("abs(0cm - 5cm)").n, 50.0)
check("round places (1dp of 10.37cm = 10.4cm)", ev("round(10.37cm, 1)").n, 104.0)
check("floor on length",  ev("floor(10.9cm)").n, 100.0)
check("sqrt",             ev("sqrt(16)").n, 4.0)
err ("sqrt of length",    "sqrt(chest)", lambda n: V.get(n))
err ("unknown function",  "frobnicate(2)")
err ("division by zero",  "10cm / 0")

print("\n== precedence and unary ==")
check("precedence",     ev("2 + 3 * 4").n, 14.0)
check("parens",         ev("(2 + 3) * 4").n, 20.0)
check("unary minus",    ev("0cm - -5cm").n, 50.0)
check("right-assoc ^",  ev("2^3^2").n, 512.0)
check("comparison",     ev("3 > 2").kind, BOOL)

print("\n== bracketed references with spaces ==")
rows = [Row("bust", "Bust", input_mm=960.0),
        Row("back_width", "Back width", formula="[Bust]/8 + 5.5"),
        Row("armhole", "Armhole depth", formula="[Back width] + 2")]
s = Sheet(rows, "cm")
out = s.solve()
check("back width", out["back_width"].n, 175.0)
check("armhole from bracketed ref", out["armhole"].n, 195.0)

print("\n== dependency ordering: rows defined out of order ==")
s2 = Sheet([Row("c", "C", formula="b + 1"),
            Row("b", "B", formula="a * 2"),
            Row("a", "A", input_mm=100.0)], "cm")
o2 = s2.solve()
check("a", o2["a"].n, 100.0)
check("b (depends on a, declared later)", o2["b"].n, 200.0)
check("c (depends on b)", o2["c"].n, 210.0)

print("\n== cycle and unknown-reference detection ==")
try:
    Sheet([Row("x","X",formula="y + 1"), Row("y","Y",formula="x + 1")], "cm").solve()
    print("FAIL  cycle detected"); fails.append("cycle")
except EvalError as e:
    print(f"ok    cycle detected -> {e}")
    if "X" not in str(e) or "Y" not in str(e):
        print("FAIL  cycle error names the rows"); fails.append("cycle names")
    else: print("ok    cycle error names the rows")
try:
    Sheet([Row("x","X",formula="nope + 1")], "cm").solve()
    print("FAIL  unknown ref detected"); fails.append("unknown")
except EvalError as e:
    print(f"ok    unknown ref detected -> {e}")

print("\n== self-reference is a cycle too ==")
try:
    Sheet([Row("x","X",formula="x + 1")], "cm").solve()
    print("FAIL  self-ref detected"); fails.append("selfref")
except EvalError as e:
    print(f"ok    self-ref detected -> {e}")

print("\n== fractional inch formatting ==")
check("38.1mm -> 1 1/2", format_inches(38.1), '1½"')
check("9.525mm -> 3/8",  format_inches(9.525), '⅜"')
check("25.4mm -> 1",     format_inches(25.4), '1"')
check("0mm -> 0",        format_inches(0.0), '0"')
check("snap to 1/8",     format_inches(26.0), '1"')
check("1/16 at denom 16", format_inches(MM_PER_IN/16, 16), '1/16"')
check("negative",        format_inches(-38.1), '-1½"')
check("ascii fallback",  format_inches(38.1, 8, False), '1 1/2"')
check("metric",          format_metric(225.0, "cm"), "22.5 cm")
check("metric trims",    format_metric(200.0, "cm"), "20 cm")

print("\n== the unit toggle: one sheet, two displays ==")
sheet = Sheet([Row("chest","Chest",input_mm=960.0),
               Row("ad","Armhole depth",formula="chest/8 + 10.5"),
               Row("bw","Back width",formula="chest/4 - 1.5")], "cm")
res = sheet.solve()
for unit, denom in (("cm", 8), ("in", 8)):
    line = ", ".join(f"{sheet.rows[k].label}={display(res[k], unit, denom)}" for k in ("chest","ad","bw"))
    print(f"      {unit}: {line}")
check("cm display", display(res["ad"], "cm"), "22.5 cm")
check("in display rounds to 1/8", display(res["ad"], "in"), format_inches(225.0, 8))
check("toggle does not change stored value", res["ad"].n, 225.0)

print("\n== scalar input rows (ease factors) ==")
s3 = Sheet([Row("bust","Bust",input_mm=960.0),
            Row("ease","Ease factor",input_mm=1.05,kind=SCALAR),
            Row("half","Half bust with ease",formula="bust/2*ease")], "cm")
check("scalar input used as multiplier", s3.solve()["half"].n, 504.0)

print("\n== a realistic multi-row draft, solved end to end ==")
draft = Sheet([
    Row("bust","Bust",input_mm=920.0),
    Row("waist","Waist",input_mm=720.0),
    Row("nape_waist","Nape to waist",input_mm=410.0),
    Row("ease","Bust ease",input_mm=60.0),
    Row("bust_e","Bust with ease",formula="bust + ease"),
    Row("quarter","Quarter bust",formula="bust_e/4"),
    Row("ad","Armhole depth",formula="bust_e/8 + 7.5"),
    Row("bw","Back width",formula="bust_e/8 + 5.5"),
    Row("chest_w","Chest width",formula="bust_e/8 + 3.5"),
    Row("neck_w","Neck width",formula="bust_e/16 + 2"),
    Row("dart","Front dart",formula="if(bust_e > 90, 7, 5.5)"),
    Row("hem","Hem to waist",formula="nape_waist + 1.5"),
    Row("ratio","Waist/bust ratio",formula="waist/bust",kind=SCALAR),
], "cm")
d = draft.solve()
for k in draft.order:
    r = draft.rows[k]
    print(f"      {r.label:22} {display(d[k],'cm'):>10}   {display(d[k],'in',8):>9}")
check("bust with ease", d["bust_e"].n, 980.0)
check("quarter",        d["quarter"].n, 245.0)
check("armhole depth",  d["ad"].n, 197.5)
check("neck width",     d["neck_w"].n, 81.25)
check("conditional dart fires", d["dart"].n, 70.0)
check("bare branch became a measurement", d["dart"].kind, LENGTH)
check("ratio is a scalar", d["ratio"].kind, SCALAR)
check("ratio value",    d["ratio"].n, 720.0/920.0, 1e-9)

print("\n== changing one input recalculates everything downstream ==")
draft.rows["bust"].input_mm = 1000.0
d2 = draft.solve()
check("bust_e follows",  d2["bust_e"].n, 1060.0)
check("quarter follows", d2["quarter"].n, 265.0)
check("armhole follows", d2["ad"].n, 207.5)
check("inputs untouched", d2["waist"].n, 720.0)

print("\n== malformed input is refused, not guessed ==")
for bad in ["chest +", "(2 + 3", "2 + + ", "foo(", "chest $ 2", "[unclosed"]:
    try:
        parse(bad); print(f"FAIL  refused {bad!r}"); fails.append(f"parse {bad}")
    except EvalError as e: print(f"ok    refused {bad!r} -> {e}")

print("\n" + ("="*60))
print(f"FAILURES: {len(fails)}" + ("" if not fails else " -> " + ", ".join(fails)))
sys.exit(1 if fails else 0)
