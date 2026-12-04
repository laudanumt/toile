"""
Reference implementation of the Toile measurement formula engine.
Purpose: prove the algorithm (tokenizer, parser, unit-aware evaluation,
dependency resolution, fractional-inch formatting) before porting to Swift.
"""
from __future__ import annotations
from dataclasses import dataclass
from fractions import Fraction
import math, re

MM_PER_IN = 25.4

# ---------------------------------------------------------------- values

LENGTH, SCALAR, BOOL = "length", "scalar", "bool"

@dataclass(frozen=True)
class Value:
    kind: str
    n: float          # length -> millimetres; scalar -> plain number; bool -> 0/1

    def __repr__(self):
        if self.kind == LENGTH: return f"{self.n:.4f}mm"
        if self.kind == BOOL:   return "true" if self.n else "false"
        return f"{self.n:g}"

class EvalError(Exception): pass

UNITS = {"mm": 1.0, "cm": 10.0, "m": 1000.0, "in": MM_PER_IN, '"': MM_PER_IN, "inch": MM_PER_IN, "inches": MM_PER_IN}

# ---------------------------------------------------------------- tokenizer

@dataclass
class Tok:
    kind: str     # num | len | ident | op | lparen | rparen | comma | end
    text: str
    val: float = 0.0

_UNIT_RE = re.compile(r'(inches|inch|mm|cm|in|m|")(?![A-Za-z0-9_])')
_OPS = ["<=", ">=", "==", "!=", "<", ">", "+", "-", "*", "/", "^"]

def tokenize(src: str) -> list[Tok]:
    toks, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if c.isspace():
            i += 1; continue
        # bracketed identifier: [Back width]
        if c == "[":
            j = src.find("]", i)
            if j < 0: raise EvalError("unclosed [ in reference")
            toks.append(Tok("ident", src[i+1:j].strip())); i = j + 1; continue
        # number, possibly a fraction and/or a unit suffix
        if c.isdigit() or (c == "." and i+1 < n and src[i+1].isdigit()):
            j = i
            while j < n and (src[j].isdigit() or src[j] == "."): j += 1
            whole = float(src[i:j])
            k = j
            # " 1/2" or "-1/2" mixed fraction, or a bare "3/8"
            m = re.match(r'(?:\s+(\d+)\s*/\s*(\d+)|-(\d+)/(\d+))', src[k:])
            frac = None
            if m and "/" in m.group(0):
                # only treat as a mixed fraction when a unit or end follows,
                # so that "chest/8" and "96 / 8" stay as division
                after = k + m.end()
                tail = src[after:].lstrip()
                if tail[:1] in ('"', "") or _UNIT_RE.match(tail):
                    num_s = m.group(1) or m.group(3)
                    den_s = m.group(2) or m.group(4)
                    frac = float(num_s) / float(den_s)
                    k = after
            if frac is None and src[i:j].isdigit():
                # a bare fraction literal, but only when a unit follows: 3/8" , 1/4in
                m2 = re.match(r'\s*/\s*(\d+)', src[j:])
                if m2:
                    rest = src[j + m2.end():]
                    stripped = rest.lstrip()
                    if _UNIT_RE.match(stripped):
                        den = float(m2.group(1))
                        if den == 0: raise EvalError("fraction with zero denominator")
                        frac = 0.0
                        whole = whole / den
                        k = j + m2.end()
            val = whole + (frac or 0.0)
            tail = src[k:].lstrip()
            pad = len(src[k:]) - len(tail)
            um = _UNIT_RE.match(tail)
            if um:
                unit = um.group(1)
                toks.append(Tok("len", f"{val}{unit}", val * UNITS[unit]))
                i = k + pad + um.end()
            else:
                toks.append(Tok("num", str(val), val)); i = k
            continue
        if c.isalpha() or c == "_":
            j = i
            while j < n and (src[j].isalnum() or src[j] in "_."): j += 1
            toks.append(Tok("ident", src[i:j])); i = j; continue
        if c == "(": toks.append(Tok("lparen", c)); i += 1; continue
        if c == ")": toks.append(Tok("rparen", c)); i += 1; continue
        if c == ",": toks.append(Tok("comma", c)); i += 1; continue
        for op in _OPS:
            if src.startswith(op, i):
                toks.append(Tok("op", op)); i += len(op); break
        else:
            raise EvalError(f"unexpected character {c!r}")
    toks.append(Tok("end", ""))
    return toks

# ---------------------------------------------------------------- AST

@dataclass
class Num:   val: float
@dataclass
class Len:   mm: float
@dataclass
class Ref:   name: str
@dataclass
class Bin:   op: str; lhs: object; rhs: object
@dataclass
class Neg:   operand: object
@dataclass
class Call:  name: str; args: list

PREC = {"<":1, ">":1, "<=":1, ">=":1, "==":1, "!=":1, "+":2, "-":2, "*":3, "/":3, "^":5}
RIGHT = {"^"}

class Parser:
    def __init__(self, toks): self.t, self.i = toks, 0
    def peek(self): return self.t[self.i]
    def next(self): self.i += 1; return self.t[self.i-1]

    def parse(self):
        node = self.expr(0)
        if self.peek().kind != "end":
            raise EvalError(f"unexpected {self.peek().text!r}")
        return node

    def expr(self, min_prec):
        lhs = self.atom()
        while True:
            t = self.peek()
            if t.kind != "op" or t.text not in PREC: break
            prec = PREC[t.text]
            if prec < min_prec: break
            self.next()
            nxt = prec if t.text in RIGHT else prec + 1
            lhs = Bin(t.text, lhs, self.expr(nxt))
        return lhs

    def atom(self):
        t = self.next()
        if t.kind == "num": return Num(t.val)
        if t.kind == "len": return Len(t.val)
        if t.kind == "op" and t.text == "-": return Neg(self.expr(4))
        if t.kind == "op" and t.text == "+": return self.expr(4)
        if t.kind == "lparen":
            node = self.expr(0)
            if self.next().kind != "rparen": raise EvalError("missing )")
            return node
        if t.kind == "ident":
            if self.peek().kind == "lparen":
                self.next()
                args = []
                if self.peek().kind != "rparen":
                    args.append(self.expr(0))
                    while self.peek().kind == "comma":
                        self.next(); args.append(self.expr(0))
                if self.next().kind != "rparen": raise EvalError("missing ) in call")
                return Call(t.text.lower(), args)
            return Ref(t.text)
        raise EvalError(f"unexpected {t.text!r}")

def parse(src: str): return Parser(tokenize(src)).parse()

def refs(node) -> set[str]:
    if isinstance(node, Ref):  return {node.name}
    if isinstance(node, Bin):  return refs(node.lhs) | refs(node.rhs)
    if isinstance(node, Neg):  return refs(node.operand)
    if isinstance(node, Call): return set().union(*[refs(a) for a in node.args]) if node.args else set()
    return set()

# ---------------------------------------------------------------- evaluation

def _coerce_pair(a: Value, b: Value, working_mm: float):
    """For + and -: a bare scalar beside a length becomes a length in the working unit."""
    if a.kind == LENGTH and b.kind == SCALAR: return a, Value(LENGTH, b.n * working_mm)
    if a.kind == SCALAR and b.kind == LENGTH: return Value(LENGTH, a.n * working_mm), b
    return a, b

def evaluate(node, resolve, working_mm: float = 10.0) -> Value:
    ev = lambda x: evaluate(x, resolve, working_mm)

    if isinstance(node, Num): return Value(SCALAR, node.val)
    if isinstance(node, Len): return Value(LENGTH, node.mm)
    if isinstance(node, Ref):
        v = resolve(node.name)
        if v is None: raise EvalError(f"unknown reference {node.name!r}")
        return v
    if isinstance(node, Neg):
        v = ev(node.operand); return Value(v.kind, -v.n)

    if isinstance(node, Bin):
        a, b = ev(node.lhs), ev(node.rhs)
        op = node.op
        if op in ("+", "-"):
            a, b = _coerce_pair(a, b, working_mm)
            if a.kind != b.kind: raise EvalError(f"cannot {op} {a.kind} and {b.kind}")
            return Value(a.kind, a.n + b.n if op == "+" else a.n - b.n)
        if op == "*":
            if a.kind == LENGTH and b.kind == LENGTH: raise EvalError("multiplying two lengths gives an area, not a measurement")
            if a.kind == LENGTH or b.kind == LENGTH: return Value(LENGTH, a.n * b.n)
            return Value(SCALAR, a.n * b.n)
        if op == "/":
            if b.n == 0: raise EvalError("division by zero")
            if a.kind == LENGTH and b.kind == LENGTH: return Value(SCALAR, a.n / b.n)
            if a.kind == LENGTH: return Value(LENGTH, a.n / b.n)
            if b.kind == LENGTH: raise EvalError("cannot divide a plain number by a length")
            return Value(SCALAR, a.n / b.n)
        if op == "^":
            if a.kind == LENGTH or b.kind == LENGTH: raise EvalError("powers need plain numbers")
            return Value(SCALAR, a.n ** b.n)
        # comparisons
        a, b = _coerce_pair(a, b, working_mm)
        if a.kind != b.kind: raise EvalError(f"cannot compare {a.kind} and {b.kind}")
        r = {"<": a.n < b.n, ">": a.n > b.n, "<=": a.n <= b.n,
             ">=": a.n >= b.n, "==": abs(a.n-b.n) < 1e-9, "!=": abs(a.n-b.n) >= 1e-9}[op]
        return Value(BOOL, 1.0 if r else 0.0)

    if isinstance(node, Call):
        name, args = node.name, node.args
        if name == "if":
            if len(args) != 3: raise EvalError("if() takes 3 arguments")
            c = ev(args[0])
            return ev(args[1]) if c.n else ev(args[2])
        vals = [ev(a) for a in args]
        if name in ("round8", "round16", "round32"):
            if len(vals) != 1: raise EvalError(f"{name}() takes 1 argument")
            v = vals[0]
            if v.kind != LENGTH: raise EvalError(f"{name}() needs a measurement")
            den = {"round8": 8, "round16": 16, "round32": 32}[name]
            inches = v.n / MM_PER_IN
            return Value(LENGTH, round(inches * den) / den * MM_PER_IN)
        if name == "round":
            v = vals[0]
            places = int(vals[1].n) if len(vals) > 1 else 0
            if v.kind == LENGTH:
                unit_val = v.n / working_mm
                return Value(LENGTH, round(unit_val, places) * working_mm)
            return Value(SCALAR, round(v.n, places))
        if name in ("min", "max"):
            if not vals: raise EvalError(f"{name}() needs arguments")
            kinds = {v.kind for v in vals}
            if kinds == {LENGTH, SCALAR}:
                vals = [v if v.kind == LENGTH else Value(LENGTH, v.n * working_mm) for v in vals]
            elif len(kinds) > 1: raise EvalError(f"{name}() needs values of one kind")
            f = min if name == "min" else max
            return Value(vals[0].kind, f(v.n for v in vals))
        if name == "abs":  return Value(vals[0].kind, abs(vals[0].n))
        if name in ("floor", "ceil"):
            v, f = vals[0], (math.floor if name == "floor" else math.ceil)
            if v.kind == LENGTH: return Value(LENGTH, f(v.n / working_mm) * working_mm)
            return Value(SCALAR, float(f(v.n)))
        if name == "sqrt":
            if vals[0].kind == LENGTH: raise EvalError("sqrt() needs a plain number")
            if vals[0].n < 0: raise EvalError("sqrt() of a negative number")
            return Value(SCALAR, math.sqrt(vals[0].n))
        raise EvalError(f"unknown function {name}()")

    raise EvalError("bad expression")

# ---------------------------------------------------------------- sheet

@dataclass
class Row:
    key: str
    label: str
    formula: str | None = None   # None => an input row
    input_mm: float | None = None # measurement rows: millimetres; number rows: the plain value
    kind: str = LENGTH           # LENGTH (a measurement) or SCALAR (a plain number, e.g. an ease factor)

class Sheet:
    """A measurement block: named rows, some typed in, some derived."""
    def __init__(self, rows: list[Row], working_unit: str = "cm"):
        self.rows = {r.key: r for r in rows}
        self.order = [r.key for r in rows]
        self.working_unit = working_unit

    @property
    def working_mm(self): return UNITS[self.working_unit]

    def _alias(self, name: str) -> str:
        if name in self.rows: return name
        low = name.strip().lower()
        for k, r in self.rows.items():
            if k.lower() == low or r.label.strip().lower() == low: return k
        return name

    def topo(self) -> list[str]:
        """Dependency order; raises on a cycle, naming the rows involved."""
        deps = {}
        for k, r in self.rows.items():
            deps[k] = {self._alias(x) for x in refs(parse(r.formula))} if r.formula else set()
            unknown = deps[k] - set(self.rows)
            if unknown: raise EvalError(f"row {r.label!r} refers to unknown {sorted(unknown)[0]!r}")
        state, out = {}, []
        def visit(k, stack):
            s = state.get(k)
            if s == 2: return
            if s == 1:
                cyc = stack[stack.index(k):] + [k]
                raise EvalError("circular formula: " + " -> ".join(self.rows[x].label for x in cyc))
            state[k] = 1
            for d in sorted(deps[k]): visit(d, stack + [k])
            state[k] = 2; out.append(k)
        for k in self.order: visit(k, [])
        return out

    def solve(self) -> dict[str, Value]:
        vals: dict[str, Value] = {}
        for k in self.topo():
            r = self.rows[k]
            if r.formula:
                v = evaluate(parse(r.formula), lambda n: vals.get(self._alias(n)), self.working_mm)
                # The row declares what it is; a formula that yields a bare number in a
                # measurement row is read in the sheet's working unit. This is what makes
                # if(bust > 90, 7, 5.5) mean 7 cm rather than the number 7.
                if r.kind == LENGTH and v.kind == SCALAR:
                    v = Value(LENGTH, v.n * self.working_mm)
                elif r.kind == SCALAR and v.kind == LENGTH:
                    raise EvalError(f"row {r.label!r} is a plain number, but its formula gives a measurement")
                vals[k] = v
            else:
                vals[k] = Value(r.kind, r.input_mm if r.input_mm is not None else 0.0)
        return vals

# ---------------------------------------------------------------- formatting

VULGAR = {(1,2):"½",(1,4):"¼",(3,4):"¾",(1,8):"⅛",(3,8):"⅜",(5,8):"⅝",(7,8):"⅞",(1,3):"⅓",(2,3):"⅔"}

def format_inches(mm: float, denom: int = 8, unicode_fracs: bool = True) -> str:
    inches = mm / MM_PER_IN
    sign = "-" if inches < 0 else ""
    inches = abs(inches)
    ticks = round(inches * denom)
    whole, rem = divmod(ticks, denom)
    if rem == 0: return f'{sign}{whole}"'
    fr = Fraction(rem, denom)
    pair = (fr.numerator, fr.denominator)
    if unicode_fracs and pair in VULGAR:
        frac_s = VULGAR[pair]
        joiner = ""
    else:
        frac_s = f"{fr.numerator}/{fr.denominator}"
        joiner = " "
    return f'{sign}{whole}{joiner}{frac_s}"' if whole else f"{sign}{frac_s}\""

def format_metric(mm: float, unit: str = "cm", places: int = 1) -> str:
    v = mm / UNITS[unit]
    s = f"{v:.{places}f}".rstrip("0").rstrip(".")
    return f"{s} {unit}" if s else f"0 {unit}"

def display(v: Value, unit: str, denom: int = 8) -> str:
    if v.kind == BOOL:   return "yes" if v.n else "no"
    if v.kind == SCALAR: return f"{v.n:g}"
    if unit in ("in", '"', "inch", "inches"): return format_inches(v.n, denom)
    return format_metric(v.n, unit)
