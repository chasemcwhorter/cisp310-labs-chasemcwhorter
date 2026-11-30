# Lab 8 — README

Name: Chase McWhorter   Date: November 29, 2026

Three questions, each with a part (a) and a part (b). Finish the lab first (`ALL 5 CHECKS PASSED`), then answer here.

- Each part says exactly what to write. Most answers are a number plus one to three sentences, in your own words.
- Every answer can be found in your own `Lab08_Strings.asm`: the comments, the data, and what the program prints. The **Where to look** line under each question tells you which part.

---

## Question 1 — Searching: `REPNE SCASB` and the direction flag

*What the lab taught: `REPNE SCASB` stops one past the match, and `CLD` decides which way it walks.*

**Where to look:** NOTES 2 and 3 at the top of the file · the comment above TODO 1 · the worked example above `StrLen` · the `deadAir` comment in the data.

**(a) The two DECs.** TODO 1 ends its arithmetic with `dec eax`. `StrLen` ends with `dec ecx`. For each one, write:

1. the number in the register just **before** the DEC, and what that number counts
2. the number just **after** the DEC
3. the one byte the DEC is taking out of the count, and why it has to come out

> TODO 1 (`dec eax`): EAX is 6 before DEC, counting the six examined bytes including A5h. After DEC it is 5. Subtracting one accounts for the matched byte itself so the result is its zero-based offset.
>
> StrLen (`dec ecx`): ECX is 22 before DEC and 21 afterward. The scan includes the null terminator, which must be removed because it is not a character in the string.

**(b) Run it backward.** In TODO 1, change the given `cld` to `std`, and add a new `cld` on the line directly after your `repne scasb` (so `printf` still gets a forward flag). Build and run. Then write:

1. the value the program printed for `streamOff`
2. two or three sentences: where did the search go, did it ever find A5h, and what was ECX when it stopped?
3. one sentence: did anything on screen warn you that this answer is wrong?

Then change it back and confirm 5 of 5 again.

> Prediction before running: The backward scan will miss A5h and exhaust ECX.
>
> `streamOff` = 68 (expected; verify by running).
>
> What the search did: The scan starts at offset 0 and moves backward into the zero-filled deadAir area. It never finds A5h and stops when ECX reaches 0.
>
> Any warning? The expected output flags streamOff as FAIL because 68 is not 5.

---

## Question 2 — Number to text: `IntToDec`

*What the lab taught: Lab 3's divide-by-10 produces the digits backwards, and Lab 5's stack turns them around.*

**Where to look:** the comment block above `IntToDec` (THE PROBLEM and the TRACE for −14) · the comments in TODO 3a and 3b.

**(a) Trace 3934.** Follow the battery value 3934 through your two loops, the same way the file traces −14. Write:

1. the four digits in the order TODO 3a **pushes** them
2. the four digits in the order TODO 3b **pops** them
3. the value IntToDec returns in EAX

> Pushed: 4, 3, 9, 3
>
> Popped: 3, 9, 3, 4
>
> EAX = 4

**(b) Why it works.** In two or three sentences, explain why the digits end up in reading order. Your answer must say:

1. which digit `div ebx` produces first — the leftmost or the rightmost
2. which pushed item a stack gives back first — the first one pushed or the last
3. how those two facts together put the digits in the right order

> DIV produces the rightmost digit first as its remainder. The stack returns the last item pushed first, so popping reverses the digits into normal reading order.

---

## Question 3 — Building the report: the pen (EDI)

*What the lab taught: `STOSB` and `REP MOVSB` move the pen themselves; after `IntToDec`, you move it.*

**Where to look:** the comment above TODO 4 (THE RULE and WHY the ADD) · the last lines of `IntToDec` · the `report:` line your program prints.

**(a) What IntToDec hands back.** Look at TODO 4b: `INVOKE IntToDec, tempWhole, edi` followed by `add edi, eax`. `tempWhole` is −1. Write:

1. the characters IntToDec writes into the report
2. the number it returns in EAX, and what that number means
3. the word on IntToDec's `PROC` line that makes EDI come back unchanged

> Characters written: -1
>
> EAX = 2, which means: two characters were written, including the minus sign.
>
> The word: USES

**(b) Forget the ADD.** Put a `;` in front of the `add edi, eax` in TODO 4b only (leave the one in 4d alone). Build and run. Then write:

1. the `report:` line exactly as the program printed it
2. one or two sentences: which characters of the correct report (`PKT 01 T=-1.4C B=3934mV`) are gone, and what was written on top of them?

Then remove the `;` and confirm 5 of 5 again.

> `report: "PKT 01 T=.4C B=3934mV"` (expected; verify by running).
>
> What happened: Without the ADD, EDI still points to the minus sign. The decimal point and digit 4 overwrite the minus sign and 1, respectively.

---

- [ ] Both experiments are undone and my program prints `ALL 5 CHECKS PASSED`
