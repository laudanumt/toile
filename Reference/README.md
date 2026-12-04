# Reference implementation

The formula engine was built and proven here first, in Python, because no Swift
toolchain was reachable. The Swift in `Sources/ToileCore/Engine/` is a line-for-line
port of this, and `Tests/ToileCoreTests/` carries the same assertions with the same
expected numbers.

Run it with `python3 test_engine.py` from this folder. All assertions should pass.

It is kept for two reasons: it documents what the engine is supposed to do, and if a
Swift test ever disagrees with it, one of the two is wrong and the difference is where
to look.

Two things this reference caught that the Swift would otherwise have inherited:

1. `1/4in` parsed as "1 divided by 4 inches" and was refused, because only the `3/8"`
   quote form counted as a fraction. Fixed generally: a fraction literal followed by any
   unit.
2. `if(bust > 90, 7, 5.5)` returned the bare number 5.5 rather than 5.5 cm, because the
   branches carry no unit. The cause was that rows had no declared kind, so that is
   where it was fixed, rather than special-casing `if()`.
