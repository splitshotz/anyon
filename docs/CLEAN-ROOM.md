# Clean room rules
Anyon makes Mac programs run by writing its own version of what macOS documents and does. It must never contain Apple's code or anything derived from it.
These rules hold for people and AI tools alike. When a rule stands in the way of making something work, the rule wins.
They follow the example of [Wine](https://gitlab.winehq.org/wine/wine/-/wikis/Clean-Room-Guidelines) and of [Darling](https://github.com/darlinghq/darling/blob/master/AGENTS.md),
whose sections 3 to 7 also bind every change to the engine. This page is a working rule, not legal advice.

## Who should not write which part
- If you have seen Apple's non-public source of a part (as an employee, under an agreement, in a leak), do not work on that part or one that does the same job.
- The same if you have disassembled or decompiled it. Unsure? Say so in the task before you write anything, without describing what you saw.

## What you may use
1. Apple's public documentation, technical notes, release notes and conference talks. Put it in your own words and link to it.
2. Standards, papers and books.
3. Open source whose licence fits the part it goes into, with its notice, address and version recorded. Apple's open source only under its own licence and
   only where that fits; "the source can be read" is not a licence.
4. What public functions do from outside: a small test program of your own, run on a Mac you may use, with inputs, results and the version of macOS written down.
   Where a test can answer the question, prefer it to any Apple document, and keep it as a test of ours. A test asks what a function does; it does not print
   out Apple's internal tables or walk through its private data.
5. What a program that is not Apple's asks for: the names it imports, the calls it makes, the errors it gets. That shows what is missing, not how Apple built it.

In doubt, leave it out and ask first. Avoid a risk that is not needed, even if it might be allowed.

## What you may never use
- Disassembly, decompilation, memory dumps or debugging inside Apple's programs, frameworks, drivers or firmware, or somebody else's notes made from them.
- Debug symbols of Apple's code, and traces of the calls that Apple's own components make among themselves. Do not put Apple's libraries in the place of ours to
  see what they do.
- Code, headers or notes of projects that were made by taking Apple's programs apart, whatever licence they carry. Check how a project got its knowledge before
  you read its source.
- Leaked or confidential material, pre-release documents under an agreement, or source published for reading only, such as corecrypto.
- Files of macOS, Xcode or its SDKs: libraries, headers, fonts, icons, symbols, sounds, pictures, shaders, localised texts. None goes into the repository, a
  download, an issue or a prompt. Users are not told to copy them from a Mac either.
- Ways around copy protection, activation, receipts, signatures or encryption. If a program needs that, it does not run in Anyon.
- Names and layouts of Apple's internals taken over to imitate them. A private function is added only when programs import it by name; what it must do comes from
  the sources above.

## Looks
Controls may work and be laid out like those of macOS. Draw them with our own code and artwork. Colours and sizes may come from public descriptions or from
looking at the screen, never from Apple's files or design kits. Fonts and symbols are free stand-ins.

## Names
Say "runs Mac apps". Never suggest that Anyon is made, tested or approved by Apple. No Apple logos, app icons or marketing pictures.

## Running software
Use a program only as its licence allows. Some licences bind a program to its maker's computers; such a program is not used for testing here.
Never share a program, its files, or shaders and crash dumps recorded from it.

## AI tools
A model may have seen things in its training that you may not use, and nobody can check that. Wine for this reason takes no AI-written code. Anyon does, and
therefore asks for more:
- Give the tool public sources to work from. Never ask it to recall, reproduce or "write it like" Apple's code, and never paste restricted material.
- Every part must be explained by its sources. An unexplained constant, internal name, odd structure or familiar comment is a warning: throw the code away and
  write it again from the documentation.
- A person reads and understands the change and answers for it. The models used are named in the pull request.
- Do not offer this code to Wine or another project that takes no AI-written code.

## Leave a trail
- Every pull request says where its knowledge came from: links, standards, or the test and the version of macOS.
- Values without a public source are marked `GUESS:` or `Observed:` in the code, with how they were found.
- The tests are the record: they state the behaviour, and they were written from it and not from Apple's code.

## When something slipped in
Stop, do not spread or quote it, and tell the maintainer which change and which file. It is taken out, the part is written again by somebody who has not seen it,
and this is recorded. Honest mistakes reported early are welcome. If Apple or anybody else sends a complaint or a takedown notice, do not answer it and do not
delete anything: pass it to the owner of the project, who gets a lawyer's advice first.
