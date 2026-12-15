# Lambek

**Lambek is a deterministic engine that understands requests in natural language through grammar and logic, without a neural network.**

Lambek reads a sentence and works out what is asked.

Then it either does the task, in a safe way, or answers a question and shows why.

It does not guess. If it does not understand, it asks or says it does not know.

```text
delete the .log files older than 30 days in D:\Logs
```

Lambek turns this sentence into one action: delete files.

It shows which files would go, waits for approval, moves them to its own trash and keeps a record.

## The goal

The goal is an engine that can be addressed freely, in the user's own words.

It should never be blocked by a formulation it has not seen.

And it should stay deterministic: every step can be followed, tested and proven. Nothing is a black box.

Today, Lambek is a first step towards that goal. It is not the finished thing.

## Why the name

The name comes from Joachim Lambek (1922-2014), a mathematician who described grammar with algebra.

His type grammar (1958) and pregroups (1999) are how Lambek reads sentences.

Lambek is a student project for the course *System Automation & Scripting* (EHB). This is the first version, `0.13.0`.

## Table of contents

- [Why not a language model](#why-not-a-language-model)
- [How it works](#how-it-works)
- [What it can do today](#what-it-can-do-today)
- [Languages](#languages)
- [Tech stack](#tech-stack)
- [Getting started](#getting-started)
- [Usage](#usage)
- [Managing servers](#managing-servers)
- [Desktop app](#desktop-app)
- [Testing](#testing)
- [Project structure](#project-structure)
- [Status and limitations](#status-and-limitations)
- [Related work](#related-work)
- [Getting help](#getting-help)
- [Contributing](#contributing)
- [Roadmap](#roadmap)
- [References](#references)
- [Acknowledgements](#acknowledgements)
- [Author and maintainer](#author-and-maintainer)

## Why not a language model

Language models are powerful, but they can invent facts or commands.

They may answer differently each time, and nobody can check why they answered what they did.

Lambek takes the other route: meaning built from rules that can be read, tested and proven.

Freedom and determinism do not exclude each other.

The freedom comes from understanding more language: more words, more forms, more ways to say the same thing.

The determinism comes from every step being a rule or a measured score that can be inspected.

## How it works

Lambek works in five steps. Each one has a bit of mathematics, shown below.

### 1. Reading

Every word gets a type. A type says what the word needs next to it, on the left or on the right.

Types are written with `a^l` (needs an `a` on the left) and `a^r` (needs one on the right).

Two neighbouring types cancel out when they fit:

```text
a^l . a  <=  1          a . a^r  <=  1
```

A sentence is understood when all the types cancel down to `s`, which stands for "a complete sentence".

Example: the verb "generate" has the type `s . a^l`, and "function" has the type `a`.

```text
(s . a^l) . a  =  s . (a^l . a)  <=  s . 1  =  s
```

So "generate a function" is a sentence. It is a calculation, not a statistical guess.

Small words ("a", "the", "of", "from", "in") are never typed by hand.

### 2. Knowing

What Lambek may conclude is written as rules (Datalog), in `engine/Lambek/Data/knowledge.dl`.

For example, one rule says that being inside a place that is inside another place means being inside both:

```text
inside(X, Z)  :-  inside(X, Y), inside(Y, Z).
```

With "Lyon is in France" and "France is in Europe", Lambek concludes "Lyon is in Europe".

Each answer can come with the facts and rules that give it (`Invoke-LambekQuery ... -Explain`).

Facts come from what the user tells Lambek and from Wikidata.

### 3. Proving

A proof can be written as a theorem for Lean 4, a proof assistant that shares no code with Lambek.

For example, "all cats are animals" becomes:

```text
forall x, cat x -> animal x
```

Lean must prove the conclusion from the premises. It must also fail to prove the opposite.

The CI runs this check on every commit, in the job "Proofs judged by Lean".

### 4. Learning

Lambek learns, but only things that can be counted and measured.

- **Forms of words** (plural, tense, lemma), from the Universal Dependencies treebanks.
- **How a sentence sounds**, with a Kneser-Ney model over the shapes of sentences, never their content.
- **Words and meanings**, from open dictionaries such as WordNet.

None of this writes the answer. It only helps Lambek read and choose.

### 5. Deciding

The riskier an action is, the surer Lambek must be of its reading: 50 %, 80 % or 95 % (low, medium, high risk).

Low risk runs directly. Medium risk needs approval.

High risk shows what would be touched and needs approval too. A deletion goes to Lambek's own trash.

An action that cannot be undone also asks for a confirmation code.

An approval is valid for 15 minutes, for that plan only.

## What it can do today

| Kind | Examples | Status |
|---|---|---|
| **Do things on a computer** | show, copy, move, rename, restore and delete files; free disk space; see disks, services, processes, the system log | Works |
| **Write code** | generate a script, function, class, module or test in PowerShell, Python, JavaScript, C#, Rust or Bash | Works |
| **Answer questions** | questions about the world (Wikidata) and about what it was told, with the proof | Partly |
| **Several machines at once** | the same request on several servers, previewed for each one | Works |
| **Several languages** | the same action from a request in any supported language | Works |
| **New domains** | a new domain is a data file; `tools/New-LambekPack.ps1` builds one from a PowerShell module | Works, first domains only |

Everything is checked before it happens.

Every step goes into an audit log. Each line holds the hash of the previous one, so a change in the past can be detected.

## Languages

Lambek reads several languages, and more are planned.

A language is data, not code.

Each pack has a `languages/` folder with one file per language. That file holds the words of the language for the pack's actions.

Adding a language therefore does not change the engine.

## Tech stack

| Part | Technology |
|---|---|
| Engine | PowerShell 7.6 module, C# (.NET 10) for heavy loops |
| Knowledge and rules | Datalog, in `.dl` files |
| Proofs | Lean 4, run as a separate check |
| Servers | PowerShell Remoting with JEA (Windows), SSH with a forced command (Linux) |
| App | Tauri (Rust) with a web front end |
| Tests and CI | Pester, PSScriptAnalyzer, GitHub Actions on Windows and Ubuntu |

## Getting started

### 1. Download

Choose one of the two methods.

**From a release.** Open [Releases](https://github.com/amingharbaoui/lambek/releases), download "Source code (zip)" and extract it.

**With git.**

```powershell
git clone https://github.com/amingharbaoui/lambek.git
cd lambek
```

### 2. Prerequisites

Lambek is a PowerShell module. PowerShell is the only required tool.

| Tool | Needed for |
|---|---|
| PowerShell 7.6 or later (Windows, Linux or macOS) | Lambek itself |
| .NET 10 SDK | Optional. Without it, the module compiles its C# parts on first use. |
| Node.js and Rust | The desktop app only |
| WinRM or SSH | Managing servers only |

### 3. First run

Open PowerShell 7 in the Lambek folder.

Load the module and one pack. Without a pack, Lambek knows no actions.

```powershell
Import-Module ./engine/Lambek/Lambek.psd1
Import-LambekPack -Path ./dsl/files
```

Turn a sentence into a plan. Nothing runs at this stage.

```powershell
$plan = New-LambekPlan 'delete the .log files older than 30 days in D:\Logs'
$plan.Status
```

`Ready` means that Lambek understood the sentence. `NeedsInput` means that it needs more information.

Simulate the plan to see what would happen:

```powershell
$simulation = Invoke-LambekPlan -Plan $plan -Simulate
$simulation.Steps.Message
```

Approve the plan, then run it:

```powershell
$approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode
Invoke-LambekPlan -Plan $plan -Approval $approval
```

When information is missing, Lambek asks instead of guessing:

```powershell
(New-LambekPlan 'delete the old logs').Status
```

The status is `NeedsInput`, because the folder is not given.

Every public function has help, for example `Get-Help New-LambekPlan -Examples`.

## Usage

A pack is a folder in `dsl/` that contains a `pack.json`.

The file holds the words, the actions, the risk of each action and the scripts.

| Pack | Purpose |
|---|---|
| `dsl/files` | show, create, copy, move, rename, restore and delete files; free disk space |
| `dsl/code` | generate code in PowerShell, Python, JavaScript, C#, Rust or Bash |
| `dsl/audit` | show the audit log |
| `dsl/system` | disks, services, processes and the system log |

To load several packs, call `Import-LambekPack` once for each.

## Managing servers

Lambek can run the same request on several servers.

On Windows it uses PowerShell Remoting with a JEA endpoint. On Linux it uses SSH with one fixed endpoint.

JEA is not available for PowerShell remoting over SSH, as Microsoft documents. On Linux, Lambek therefore rebuilds the same guarantees with the means of Linux.

Setup:

1. Copy `servers.example.psd1` to `servers.psd1` in the Lambek data folder (`%LOCALAPPDATA%\Lambek` on Windows). Describe the servers in it. The file contains no passwords.
2. Install the endpoint on each server with `tools/Install-LambekEndpoint.ps1` (Windows) or `tools/Install-LambekLinuxEndpoint.ps1` (Linux).
3. Name the servers in the request, for example `show the files larger than 1 GB in D:\Logs on all web servers`.

For a high-risk request, Lambek works on one server at a time and stops at the first failure.

## Desktop app

The app is built with Tauri and calls the same module. It has been tested on Windows.

```powershell
cd app
npm install
npm run tauri dev
```

## Testing

Run the analysis and all tests:

```powershell
./build.ps1
```

Measure how many sentences Lambek understands, asks about, or gets wrong:

```powershell
./build.ps1 -Task Benchmark
```

Write Lambek's answer to every benchmark sentence, together with one hash:

```powershell
./build.ps1 -Task Fingerprint -OutFile fingerprint.txt
```

The CI runs the tests on Windows and Ubuntu and requires the same fingerprint on both. A third job lets Lean 4 check the proofs.

## Project structure

| Folder | Content |
|---|---|
| `engine/Lambek` | The module: public and private functions, C# code, data |
| `engine/tests` | Pester tests |
| `dsl` | The packs |
| `endpoint` | The endpoint that runs on a server |
| `tools` | Helper scripts: installers, data building, measurements |
| `bench` | The benchmarks and the first measurement |
| `app` | The desktop app |

## Status and limitations

Working today:

- reading sentences with pregroup grammar, in several languages
- the packs for files, system, audit and code
- preview, approval, execution and audit log
- servers over WinRM/JEA and SSH
- proofs checked by Lean
- the desktop app
- a CI on Windows and Ubuntu that requires identical answers on both

Not yet available:

- **Universality.** Lambek is designed for it, but today it covers a few domains and only what its grammar and packs cover. An unknown wording gives a question or "I do not know", never an action based on a guess.
- **Coverage.** On 19 October 2026 (`bench/baseline.json`), Lambek read 65 of 120 real test sentences correctly, left 48 unanswered and was wrong on 7. A new measurement is due.
- **Languages.** Coverage differs per language and has not been measured for each one yet.
- **Learning.** Lambek learns words and phrasings from what it executes. The same request gives the same result with the same learned data and the same date. The benchmarks start from an empty data folder.
- **Code layout.** 111 of the 214 `.ps1` files of the module contain more than one function.
- **Platforms.** Windows is the most tested system. Linux is covered by the CI.
- **Out of scope.** Software installation, users and permissions.

## Related work

Lambek is not the only way to turn language into actions. The closest projects differ in what they rely on.

| Project | Approach | Difference with Lambek |
|---|---|---|
| [ShellGPT](https://github.com/TheR1D/shell_gpt), [ai-shell](https://github.com/BuilderIO/ai-shell) and similar tools | A large language model turns a sentence into a shell command | The command is generated by the model, so it can vary and cannot be proven. Lambek only runs actions from its own list. |
| [Grammatical Framework](https://www.grammaticalframework.org/) | A programming language for multilingual grammars, used for controlled languages and translation | Grammars are written in GF's own language. Lambek also uses grammar, and learns words and forms from open data. |
| [DisCoPy](https://github.com/oxford-quantum-group/discopy) | A Python library for computing with string diagrams, used for compositional models of language | A research library. Lambek is an application that acts on a system. |

Lambek tries to combine three things: a pregroup reading, rules with proofs, and actions that are previewed, approved and recorded.

## Getting help

Open an [issue](https://github.com/amingharbaoui/lambek/issues) for a question, a bug or a suggestion.

Describe the input, the expected result and the actual result.

## Contributing

Lambek is a course project. Suggestions and bug reports are welcome as issues.

The code is not open for reuse. See the license shown on the repository page.

## Roadmap

- Understand more sentences, in more languages.
- Cover more domains.
- Stay deterministic: every answer can be followed, tested and proven.

## References

1. Lambek, J. (1958). The mathematics of sentence structure. *The American Mathematical Monthly*, 65(3), 154-170.
   <https://doi.org/10.1080/00029890.1958.11989160>
2. Lambek, J. (1999). Type grammar revisited. In A. Lecomte, F. Lamarche & G. Perrier (Eds.), *Logical Aspects of
   Computational Linguistics* (LNAI 1582, pp. 1-27). Springer.
3. Lambek, J. (2001). Type grammars as pregroups. *Grammars*, 4, 21-39. <https://doi.org/10.1023/A:1011444711686>
4. de Marneffe, M.-C., Manning, C. D., Nivre, J., & Zeman, D. (2021). Universal Dependencies. *Computational
   Linguistics*, 47(2), 255-308. <https://doi.org/10.1162/coli_a_00402>
5. Miller, G. A. (1995). WordNet: A lexical database for English. *Communications of the ACM*, 38(11), 39-41.
   <https://doi.org/10.1145/219717.219748>
6. Vrandecic, D., & Kroetzsch, M. (2014). Wikidata: A free collaborative knowledgebase. *Communications of the ACM*,
   57(10), 78-85. <https://doi.org/10.1145/2629489>
7. de Moura, L., & Ullrich, S. (2021). The Lean 4 theorem prover and programming language. In *Automated Deduction -
   CADE 28* (pp. 625-635). Springer. <https://doi.org/10.1007/978-3-030-79876-5_37>
8. Microsoft. Just Enough Administration (JEA). PowerShell documentation.
   <https://learn.microsoft.com/powershell/scripting/learn/remoting/jea/overview>
9. Microsoft. PowerShell remoting over SSH. PowerShell documentation.
   <https://learn.microsoft.com/powershell/scripting/security/remoting/ssh-remoting-in-powershell>

### Tools used

Claude (Anthropic), Perplexity and ChatGPT (OpenAI) were used for research, for the structure of the documents and for help with general knowledge. All output was checked by the author.

## Acknowledgements

Thanks to Joachim Lambek for the grammars.

Thanks to the authors of Universal Dependencies, WordNet and its national versions, Wikidata, Mozilla Common Voice, Tatoeba and the Leipzig Corpora Collection, and to the Lean community.

Every data source and its licence is listed in the `SOURCES.md` files under `engine/Lambek/Data`.

## Author and maintainer

Amin Gharbaoui, [github.com/amingharbaoui](https://github.com/amingharbaoui)
