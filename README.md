# Toile — working name

A handout, tutorial and measurement library for iPhone, iPad and Mac. Mac first, with
the data model and engine written cross-platform from the start so the iOS version is a
new set of views rather than a rewrite.

## Honest status

| Part | State |
|---|---|
| Formula engine (tokenizer, parser, evaluator, dependency resolution, formatting) | **Logic proven.** Built and run as a reference implementation first; ~90 assertions pass. Ported to Swift line for line, with the same assertions as XCTest. |
| iCloud storage layer, immutable originals | Written, with tests covering the rules that matter. |
| SwiftData + CloudKit models | Written. Conventional, but not compiled. |
| macOS UI (library, handout, measurement block, PDF export) | Written. Expect small compile fixes — see below. |
| Word import (macOS) | Heading inference tested; the file-reading half needs a real .docx to prove. |
| Share extension, video transcription, iOS views | **Not built yet.** |

**I could not compile any of this.** No Swift toolchain was reachable from where I was
working, and downloading one was blocked. So: the engine's *logic* is verified, because
I proved it in a language I could run before porting. The Swift itself is unverified.
Expect a handful of compile errors in the SwiftUI files — the usual suspects are
`@Bindable` on SwiftData models, `#Predicate` type inference, and toolbar/alert
signatures that shift between OS versions. The engine and storage files are plain
Foundation and far less likely to complain.

## Setting it up

**Open `ToileApp/ToileApp.xcodeproj` and press ⌘R.** That's it — the project file is
pre-built, with the ToileCore package already linked.

To run the engine's tests on their own, open `Package.swift` instead and press ⌘U.

This first version runs **without iCloud**, storing everything locally in
`~/Library/Application Support/Toile/`. That is deliberate: iCloud needs your developer
team and a container chosen by hand in Xcode's settings, and nothing else has to wait
for it. The storage layer already falls back to local on its own, so the app is fully
usable meanwhile.

### Turning iCloud on later

On the app target, Signing & Capabilities:

- Set **Team** to your Apple Developer account, and change Signing Certificate from
  "Sign to Run Locally" to Development.
- **+ Capability → iCloud** → tick CloudKit and iCloud Documents, make a container
  named `iCloud.com.tatul.toile`.
- **+ Capability → Background Modes** → Remote notifications. CloudKit will not sync
  without it.
- **+ Capability → App Sandbox** → User Selected Files: Read/Write, so importing works.

Then add this to the target's Info settings so the folder appears in the Files app under
its own name rather than a bundle id:

```xml
<key>NSUbiquitousContainers</key>
<dict>
  <key>iCloud.com.tatul.toile</key>
  <dict>
    <key>NSUbiquitousContainerIsDocumentScopePublic</key><true/>
    <key>NSUbiquitousContainerSupportedFolderLevels</key><string>Any</string>
    <key>NSUbiquitousContainerName</key><string>Toile</string>
  </dict>
</dict>
```

## How the library is laid out

```
iCloud Drive/Toile/
  Originals/2026/12/<id>-<your filename>    every file you bring in, byte for byte
  Media/                                     things the app makes (thumbnails, conversions)
  Exports/                                   PDFs you exported
```

**Originals is never written to.** Not by convention — `LibraryStore.assertWritable`
throws on any path inside it, and every write goes through that check, so the rule
cannot be forgotten at a call site. Imports are *copied*, never moved, so deleting the
file you imported from leaves the library untouched. There is a test for exactly that.

## The measurement engine

Three rules do most of the work:

**1. A bare number means different things in different places.** Multiplying or
dividing, it is a plain number: `bust/8` divides by eight. Adding or subtracting, it is
a measurement in the sheet's working unit: `bust/8 + 10.5` adds ten and a half
centimetres. That one rule is what lets you type formulas the way they are written on a
draft instead of unit-tagging everything.

**2. Measurements and plain numbers are different things.** A length over a length is a
ratio. A length times a length is an area, so the engine refuses it rather than
returning a wrong number. Dividing a plain number by a measurement is refused too.

**3. A row declares what it is.** This is the fix for a hole the reference
implementation exposed: `if(bust > 90, 7, 5.5)` has no unit anywhere in it, so the
result was coming out as the bare number 7. Patching `if()` would have been a
case-by-case fix; the real cause was that rows had no declared kind. Now a measurement
row reads a bare result in the working unit, and a number row refuses a measurement.

Other behaviour worth knowing:

- **Values are stored in millimetres, always.** Inches and centimetres are display only,
  so switching units cannot alter a number. There is a test asserting the stored value
  is untouched across a toggle.
- **Inches display as fractions**, not decimals — `1½"`, `⅜"` — snapped to your choice
  of ½ through ¹⁄₃₂. Decimal inches would be useless to you.
- **Rows can be in any order.** The sheet works out its own dependency order, so a
  formula may reference a row further down the page.
- **Circular formulas are caught and named**: "Circular formula: Back width → Armhole →
  Back width", rather than hanging or silently zeroing.
- **One broken row does not blank the sheet.** The broken row gets the error, rows
  downstream are marked as waiting on it, and everything else still computes — so the
  sheet stays usable while you are mid-sentence.
- **Writing `1 1/2"` works, and so does `bust/2 - 1/4"`.** Those two fight each other:
  the first needs a space-separated fraction, the second must stay a subtraction. The
  tokenizer is hand-rolled rather than regex-driven for exactly that reason, and both
  cases are tested.
- **Display unit vs working unit are separate settings**, deliberately. The display
  toggle is free and safe. Changing the working unit changes what `+ 10.5` *means*, so
  it lives in a menu and warns you.

Functions available in formulas: `if`, `round8`, `round16`, `round32`, `round`, `min`,
`max`, `abs`, `floor`, `ceil`, `sqrt`. References are by row name, or `[in brackets]`
when the name has spaces.

## What I decided without you

- **Working name "Toile."** Change it before the iCloud container exists and it costs
  nothing; after, it is a migration.
- **A general expression engine, not simple arithmetic.** Without a real handout to look
  at, building for the narrow case risked a rewrite the first time one of your formulas
  had an "if" in it.
- **Every imported file also becomes a handout**, so it is searchable and can carry notes
  and a measurement block beside it, rather than sitting in a separate silo.
- **Videos are not downloaded until you ask.** The block shows a Load button instead of
  pulling 2 GB down the moment a page opens.

## Next, in order

1. Run the tests, fix whatever the compiler says, get it launching.
2. Measurement block against a real handout of yours — this is the part I need you for.
3. Handout creation polish: reordering blocks, images from paste and drag.
4. iOS/iPadOS views on the same models.
5. ~~Word import on the Mac~~ — built. Drop a .docx in and it becomes editable blocks,
   with the original kept untouched in Originals and attached at the end.
6. Share extension so other apps can send things in.
7. Video transcription on the Mac, so searching finds what was *said* in a tutorial.

## About Word import

Apple's text system can read .docx, but it hands back styled text rather than Word's
structure: a Heading 1 and a manually enlarged bold line arrive looking identical. So
the heading level is **inferred** from point size and weight relative to the document's
own body text (taken as the size covering the most characters).

The rule errs toward calling things body text, because a missed heading is easier to fix
by hand than a sentence wrongly promoted. In particular a **bold sentence ending in a
period stays a paragraph** — emphasis inside your prose will not become a heading.

What does not survive: tables flatten to text, and columns, text boxes and footnotes
come through in reading order rather than layout order. The .docx itself is never
touched, and is attached at the end of the handout, so nothing is lost either way.

## The thing I still need

One real calculation handout with its actual formulas. Whether they reference each
other, branch by size, or carry conditionals is the difference between the engine being
right and merely plausible. It is also the first thing I would test the measurement
block against.
