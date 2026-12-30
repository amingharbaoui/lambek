# Lambek

**Lambek is a symbolic artificial intelligence. It reads plain language with grammar, reasons with logic, acts safely on files and servers, and can show why it answers what it answers. It uses no language model.**

Lambek reads a sentence and works out what is asked. It then either does the task, in a safe way, or answers the question and shows why. It does not guess: when it does not understand, it asks or says that it does not know.

```text
delete the .log files older than 30 days in D:\Logs
```

Lambek turns this sentence into one action, deleting files. It shows which files would be deleted, waits for approval, moves them to its own trash and keeps a record.

## The goal

The goal is a universal intelligence that can be addressed freely, in the user's own words, in any language and on any subject. It should read, speak, understand and reason, and never be blocked by a formulation it has not seen.

It should grow by itself by reading public data, as a language model grows from text, but keep only what it can check. Every answer should come with its proof and say what is proven, what was read in a source and what is only supposed.

It should stay deterministic: every step can be followed, tested and proven. Nothing in it is written for one language; what depends on a language is data learned from open sources. Learning components may propose, but only rules and proofs decide.

Lambek is a first step towards that goal, not the finished thing.

## Why the name

The name comes from Joachim Lambek (1922-2014), a mathematician who described grammar with algebra. His type grammar (Lambek, 1958) and his pregroups (Lambek, 1999, 2001) are how Lambek reads sentences.

Lambek is a student project for the course *System Automation & Scripting* (EHB). This is version `0.13.0`.

## Table of contents

- [Why not a language model](#why-not-a-language-model)
- [How it works](#how-it-works)
- [What version 0.13.0 can do](#what-version-0130-can-do)
- [Results](#results)
- [Parameters](#parameters)
- [Languages](#languages)
- [Analysis and design choices](#analysis-and-design-choices)
- [Tech stack](#tech-stack)
- [Getting started](#getting-started)
- [Usage](#usage)
- [Managing servers](#managing-servers)
- [Desktop app](#desktop-app)
- [Testing](#testing)
- [Tested on](#tested-on)
- [Project structure](#project-structure)
- [Status and limitations](#status-and-limitations)
- [Related work](#related-work)
- [Getting help](#getting-help)
- [Contributing](#contributing)
- [Roadmap](#roadmap)
- [License](#license)
- [References](#references)
- [Acknowledgements](#acknowledgements)
- [Author and maintainer](#author-and-maintainer)

## Why not a language model

Language models are powerful, but they can invent facts or commands, they may answer differently each time, and nobody can check why they answered what they did. Lambek takes the other route: meaning built from rules that can be read, tested and proven.

Freedom and determinism do not exclude each other. The freedom comes from understanding more language: more words, more forms, more ways to say the same thing. The determinism comes from every step being a rule or a measured score that can be inspected.

## How it works

Lambek works in five steps, each based on a piece of mathematics.

### 1. Reading

Every word gets a type, which says what the word needs next to it: `a^l` needs an `a` on its left, `a^r` needs one on its right. Two neighbouring types cancel out when they fit:

```text
a^l . a  <=  1          a . a^r  <=  1
```

A sentence is understood when all the types cancel down to `s`, "a complete sentence". The verb "generate" has the type `s . a^l` and "function" has the type `a`, so "generate a function" is a sentence:

```text
(s . a^l) . a  =  s . (a^l . a)  <=  s . 1  =  s
```

This is a calculation, not a statistical guess. Small words ("a", "the", "of", "from", "in") are never typed by hand.

### 2. Knowing

What Lambek may conclude is written as Datalog rules, in `engine/Lambek/Data/knowledge.dl`. One rule says that being inside a place that is inside another place means being inside both:

```text
inside(X, Z)  :-  inside(X, Y), inside(Y, Z).
```

From "Lyon is in France" and "France is in Europe", Lambek concludes "Lyon is in Europe". Facts come from what the user tells Lambek and from Wikidata (Vrandečić & Krötzsch, 2014), and each answer can come with the facts and rules that give it (`Invoke-LambekQuery ... -Explain`).

### 3. Proving

A proof can be written as a theorem for Lean 4 (de Moura & Ullrich, 2021), a proof assistant that shares no code with Lambek. "All cats are animals" becomes:

```text
forall x, cat x -> animal x
```

Lean must prove the conclusion from the premises, and must fail to prove the opposite. The CI runs this check on every commit, in the job "Proofs judged by Lean".

### 4. Learning

Lambek learns only what can be counted and measured:

- **Forms of words** (plural, tense, lemma), from the Universal Dependencies treebanks (de Marneffe et al., 2021).
- **How a sentence sounds**, with a Kneser-Ney model over the shapes of sentences, never their content.
- **Words and meanings**, from open dictionaries such as WordNet (Miller, 1995).

None of this writes the answer; it only helps Lambek read and choose.

### 5. Deciding

The riskier an action is, the surer Lambek must be of its reading: 50 %, 80 % or 95 % for low, medium and high risk. Low risk runs directly, medium risk needs approval, and high risk shows what would be touched before it asks for approval. A deletion goes to Lambek's own trash, and an action that cannot be undone also asks for a confirmation code. An approval is valid for 15 minutes, for that plan only.

Before all of this, Lambek reads and changes nothing on your computer outside the folders you let it work in. When a request needs another folder, it asks first, and the access you give is kept until you take it back.

A request that names no folder, such as "find the PDF files", looks in all the folders you gave. Lambek keeps an index of them and brings it up to date before each search: only the folders that changed are read again.

## What version 0.13.0 can do

Version `0.13.0`, December 2026.

| Kind | Examples | Status |
|---|---|---|
| **Do things on a computer** | show, copy, move, rename, restore and delete files; free disk space; see disks, services, processes, the system log | Works |
| **Write code** | generate a script, function, class, module or test in PowerShell, Python, JavaScript, C#, Rust or Bash | Works |
| **Answer questions** | questions about the world (Wikidata) and about what it was told, with the proof | Partly |
| **Several machines at once** | the same request on several servers, previewed for each one | Works |
| **Several languages** | the same action from a request in any supported language | Works |
| **New domains** | a new domain is a data file; `tools/New-LambekPack.ps1` builds one from a PowerShell module | Works, first domains only |

Everything is checked before it happens. Every step goes into an audit log in which each line holds the hash of the previous one, so a change in the past can be detected.

## Results

Every figure comes from a benchmark in the `bench` folder. A right answer is the expected action or the expected answer. When Lambek does not understand, it asks or says so; that counts as "no answer", not as wrong.

The first graph is the honest one: 120 real sentences, never written for Lambek and never looked at to improve it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/test-dark.svg">
  <img alt="Frozen test of 120 real sentences. October 2026: 65 right, 48 without an answer, 7 wrong. December 2026: 77 right, 42 without an answer, 1 wrong." src="docs/images/test-light.svg">
</picture>

The next sets are also used to find and correct mistakes, so their figures are kinder.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/benchmarks-dark.svg">
  <img alt="Benchmarks of 30 December 2026, right, without an answer and wrong, for each set; the figures are in the table below." src="docs/images/benchmarks-light.svg">
</picture>

<!-- results -->
| Set | Sentences | Right | No answer | Wrong | Wrong actions | Wrong at most (95 %) |
|---|---:|---:|---:|---:|---:|---:|
| Frozen test, October 2026 | 120 | 65 (54 %) | 48 | 7 | 2 | 10.7 % |
| Frozen test, December 2026 | 120 | 77 (64 %) | 42 | 1 | 0 | 3.9 % |
| Conversations: free messages, as in the app | 221 | 213 (96 %) | 8 | 0 | 0 | 1.3 % |
| Real sentences: requests to a voice assistant and questions, never written for Lambek | 150 | 112 (75 %) | 38 | 0 | 0 | 2.0 % |
| Out of its domain: requests Lambek must mostly refuse | 505 | 502 (99 %) | 0 | 3 | 0 | 1.5 % |
| World questions: hard questions on Wikidata, in six languages | 480 | 12 (3 %) | 466 | 2 | 0 | 1.3 % |
<!-- /results -->

"Wrong at most" is the highest rate of wrong answers that these counts still allow, with 95 % confidence, for sentences like those of the set.

What the figures say:

- Lambek is careful: on the 1,356 sentences of the four sets of today it is wrong 5 times, and never ran a wrong action.
- Lambek still misses a lot: about a third of the real sentences get no answer, and almost all the hard questions about the world.

The sentences come from MASSIVE (FitzGerald et al., 2023) and Mintaka (Sen et al., 2022); the conversations were written for this project. The last measure on the frozen test is from 15 December 2026.

## Parameters

A parameter is a number that Lambek learned from data and uses to read or to speak. It is not a word, a fact or a rule: those are data that can be read as they are.

<!-- parameters -->
Lambek has **9,972,502 parameters** today.

| Part | Parameters | What they do | Learned from |
|---|---:|---|---|
| Words, 7 languages | 8,147,741 | Say what each word is in its sentence (noun, verb, plural, past) and its dictionary form | Universal Dependencies |
| Fluency, French and English | 1,684,879 | Say how natural a sentence sounds, to choose between two ways of saying the same answer | Mozilla Common Voice, Europarl |
| Proposer | 139,882 | Suggest an action when the grammar cannot read a sentence; it never decides | Examples of the packs, varied |
<!-- /parameters -->

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/parameters-dark.svg">
  <img alt="Parameters that read words, by language; the total is in the table above." src="docs/images/parameters-light.svg">
</picture>

**What one parameter means.** Take the clue "the word ends in *-ing*". Lambek holds one number for "this clue points to a verb" and another for "this clue points to a noun". It adds the numbers of all the clues in the sentence and keeps the class with the highest sum. Every number can be opened and explained.

**How they were learned.** Lambek read about three million words that linguists had already labelled (de Marneffe et al., 2021). Each time it guessed wrong, the numbers of the wrong class went down by one and those of the right class went up by one. The averages were kept, and the numbers that ended at zero were dropped. This method is an averaged perceptron. The numbers are integers, so the same training always gives the same model. The numbers of the fluency part come from counting which words follow each other.

**What they do not do.** The parameters say what a word probably is. The grammar decides whether the sentence holds together, the rules decide what follows, and the user approves what is risky. More parameters are not the goal: a language has more of them mostly because its labelled texts are longer.

`tools/Measure-LambekParameters.ps1` counts them, and `tools/Update-LambekReadme.ps1` writes these tables and graphs again after a change.

## Languages

Lambek reads several languages, and more are planned. A language is data, not code: each pack has a `languages/` folder with one file per language, holding the words of that language for the pack's actions. Adding a language does not change the engine.

## Analysis and design choices

Files on servers are often cleaned up by hand or with loose scripts. One wrong path deletes files for good, on every server at once, and nobody can show afterwards who approved it. The full analysis (the situation, the risks, a SWOT and the reason for each choice) is in [docs/analyse.md](docs/analyse.md), in Dutch.

The main choices:

| Choice | Instead of | Why |
|---|---|---|
| Lambek's grammar to read a request | A language model | The same sentence always gives the same action |
| Its own planner for several servers | `Invoke-Command -ThrottleLimit` | A throttle limits the speed, not the damage: a failure on one server does not stop the others (Microsoft, n.d.-a). Lambek stops at the first failure for a deletion, an idea taken from Ansible (Ansible project contributors, n.d.) |
| JEA on Windows, one forced command over SSH on Linux | Plain remoting | A server only runs what its endpoint allows |
| Its own trash | `Remove-Item` | A deletion can be undone |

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

Clone the repository, or use **Code → Download ZIP** on GitHub:

```powershell
git clone https://github.com/amingharbaoui/lambek.git
cd lambek
```

### 2. Prerequisites

Lambek is a PowerShell module, so PowerShell is the only required tool.

| Tool | Needed for |
|---|---|
| PowerShell 7.6 or later (Windows, Linux or macOS) | Lambek itself |
| .NET 10 SDK | Optional. Without it, the module compiles its C# parts on first use. |
| Node.js and Rust | The desktop app only |
| WinRM or SSH | Managing servers only |

### 3. First run

Open PowerShell 7 in the Lambek folder and load the module with one pack. Without a pack, Lambek knows no actions.

```powershell
Import-Module ./engine/Lambek/Lambek.psd1
Import-LambekPack -Path ./dsl/files
```

Turn a sentence into a plan. Nothing runs at this stage: `Ready` means that Lambek understood the sentence, `NeedsInput` that it needs more information.

```powershell
$plan = New-LambekPlan 'delete the .log files older than 30 days in D:\Logs'
$plan.Status
```

Lambek works only in the folders you let it work in. Give it the folder once; it keeps it until you take it back with `Revoke-LambekAccess`:

```powershell
Grant-LambekAccess -Path D:\Logs
```

Simulate the plan to see what would happen, then approve it and run it:

```powershell
$simulation = Invoke-LambekPlan -Plan $plan -Simulate
$simulation.Steps.Message
$approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode
Invoke-LambekPlan -Plan $plan -Approval $approval
```

When information is missing, Lambek asks instead of guessing. Here the status is `NeedsInput`, because the folder is not given:

```powershell
(New-LambekPlan 'delete the old logs').Status
```

Every public function has help, for example `Get-Help New-LambekPlan -Examples`.

## Usage

A pack is a folder in `dsl/` with a `pack.json` that holds the words, the actions, the risk of each action and the scripts. Load several packs by calling `Import-LambekPack` once for each.

| Pack | Purpose |
|---|---|
| `dsl/files` | show, create, copy, move, rename, restore and delete files; free disk space |
| `dsl/code` | generate code in PowerShell, Python, JavaScript, C#, Rust or Bash |
| `dsl/audit` | show the audit log |
| `dsl/system` | disks, services, processes and the system log |

## Managing servers

Lambek can run the same request on several servers. On Windows it uses PowerShell Remoting with a JEA endpoint. JEA (Microsoft, n.d.-b) is not available for PowerShell remoting over SSH (Microsoft, n.d.-c), so on Linux Lambek uses SSH with one fixed endpoint that rebuilds the same guarantees.

1. Copy `servers.example.psd1` to `servers.psd1` in the Lambek data folder (`%LOCALAPPDATA%\Lambek` on Windows) and describe the servers in it. The file contains no passwords.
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

```powershell
./build.ps1                                              # analysis and all tests
./build.ps1 -Task Benchmark                              # sentences understood, asked about or wrong
./build.ps1 -Task Fingerprint -OutFile fingerprint.txt   # the answer to every benchmark sentence, with one hash
```

The CI runs the tests on Windows and Ubuntu and requires the same fingerprint on both. A third job lets Lean 4 check the proofs.

## Tested on

| System | How | What was tested |
|---|---|---|
| Windows 11 Home 26H2 (build 26300.10253), PowerShell 7.6.11 | By hand | The module and the desktop app |
| Windows and Ubuntu, on GitHub Actions | On every commit | Code analysis, all tests, and the same answers on both |
| WIN01: the same PC, over WinRM to itself | By hand, in the lab | The JEA endpoint: preview, delete, trash |
| LNX01: Kali Linux in WSL2 on that PC, over SSH | By hand, in the lab | The Linux endpoint |

Both lab servers run on one computer, so the network between two separate machines has not been tested yet. macOS has not been tested.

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
| `docs` | The analysis of the situation and of the choices |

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
- **Coverage.** On 15 December 2026, Lambek read 77 of 120 real test sentences correctly, left 42 unanswered and was wrong on 1, with no wrong action (first measurement, 22 October: 65, 48, 7).
- **Languages.** Coverage differs per language and has not been measured for each one yet.
- **Learning.** Lambek learns words and phrasings from what it executes. The same request gives the same result with the same learned data and the same date. The benchmarks start from an empty data folder.
- **Platforms.** Windows is the most tested system. Linux is covered by the CI.
- **Out of scope.** Software installation, users and permissions.

## Related work

Lambek is not the only way to turn language into actions; the closest projects differ in what they rely on.

| Project | Approach | Difference with Lambek |
|---|---|---|
| [ShellGPT](https://github.com/TheR1D/shell_gpt), [ai-shell](https://github.com/BuilderIO/ai-shell) and similar tools | A large language model turns a sentence into a shell command | The command is generated by the model, so it can vary and cannot be proven. Lambek only runs actions from its own list. |
| [Grammatical Framework](https://www.grammaticalframework.org/) | A programming language for multilingual grammars, used for controlled languages and translation | Grammars are written in GF's own language. Lambek also uses grammar, and learns words and forms from open data. |
| [DisCoPy](https://github.com/oxford-quantum-group/discopy) | A Python library for computing with string diagrams, used for compositional models of language | A research library. Lambek is an application that acts on a system. |

Lambek combines three things: a pregroup reading, rules with proofs, and actions that are previewed, approved and recorded.

## Getting help

Open an [issue](https://github.com/amingharbaoui/lambek/issues) for a question, a bug or a suggestion, and describe the input, the expected result and the actual result.

## Contributing

Lambek is a course project. Suggestions and bug reports are welcome as issues. The code is not open for reuse; see [License](#license).

## Roadmap

- Understand more sentences, in more languages.
- Cover more domains.
- Stay deterministic: every answer can be followed, tested and proven.

## License

All rights reserved. You may read, download and run Lambek to evaluate it or to try it for yourself, not to reuse or sell it. The data keeps its own licences. See the [LICENSE](LICENSE) file.

## References

The references follow the APA style, 7th edition.

Ansible project contributors. (n.d.). *Error handling in playbooks*. Ansible Documentation. Retrieved December 30, 2026, from <https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_error_handling.html>

de Marneffe, M.-C., Manning, C. D., Nivre, J., & Zeman, D. (2021). Universal Dependencies. *Computational Linguistics*, *47*(2), 255–308. <https://doi.org/10.1162/coli_a_00402>

de Moura, L., & Ullrich, S. (2021). The Lean 4 theorem prover and programming language. In A. Platzer & G. Sutcliffe (Eds.), *Automated deduction – CADE 28* (pp. 625–635). Springer. <https://doi.org/10.1007/978-3-030-79876-5_37>

FitzGerald, J., Hench, C., Peris, C., Mackie, S., Rottmann, K., Sanchez, A., Nash, A., Urbach, L., Kakarala, V., Singh, R., Ranganath, S., Crist, L., Britan, M., Leeuwis, W., Tur, G., & Natarajan, P. (2023). MASSIVE: A 1M-example multilingual natural language understanding dataset with 51 typologically-diverse languages. In A. Rogers, J. Boyd-Graber, & N. Okazaki (Eds.), *Proceedings of the 61st Annual Meeting of the Association for Computational Linguistics (Volume 1: Long papers)* (pp. 4277–4302). Association for Computational Linguistics. <https://doi.org/10.18653/v1/2023.acl-long.235>

Lambek, J. (1958). The mathematics of sentence structure. *The American Mathematical Monthly*, *65*(3), 154–170. <https://doi.org/10.1080/00029890.1958.11989160>

Lambek, J. (1999). Type grammar revisited. In A. Lecomte, F. Lamarche, & G. Perrier (Eds.), *Logical aspects of computational linguistics* (pp. 1–27). Springer. <https://doi.org/10.1007/3-540-48975-4_1>

Lambek, J. (2001). Type grammars as pregroups. *Grammars*, *4*, 21–39. <https://doi.org/10.1023/A:1011444711686>

Microsoft. (n.d.-a). *Invoke-Command*. Microsoft Learn. Retrieved December 30, 2026, from <https://learn.microsoft.com/powershell/module/microsoft.powershell.core/invoke-command>

Microsoft. (n.d.-b). *Overview of Just Enough Administration (JEA)*. Microsoft Learn. Retrieved December 30, 2026, from <https://learn.microsoft.com/powershell/scripting/security/remoting/jea/overview>

Microsoft. (n.d.-c). *PowerShell remoting over SSH*. Microsoft Learn. Retrieved December 30, 2026, from <https://learn.microsoft.com/powershell/scripting/security/remoting/ssh-remoting-in-powershell>

Miller, G. A. (1995). WordNet: A lexical database for English. *Communications of the ACM*, *38*(11), 39–41. <https://doi.org/10.1145/219717.219748>

Sen, P., Aji, A. F., & Saffari, A. (2022). Mintaka: A complex, natural, and multilingual dataset for end-to-end question answering. In N. Calzolari et al. (Eds.), *Proceedings of the 29th International Conference on Computational Linguistics* (pp. 1604–1619). International Committee on Computational Linguistics. <https://aclanthology.org/2022.coling-1.138/>

Vrandečić, D., & Krötzsch, M. (2014). Wikidata: A free collaborative knowledgebase. *Communications of the ACM*, *57*(10), 78–85. <https://doi.org/10.1145/2629489>

### Where the research was found

Papers and theses were searched in these open repositories:

- [arXiv](https://arxiv.org): mathematics, computer science, physics and AI
- [HAL](https://hal.science): French and European articles and theses
- [OpenAlex](https://openalex.org): map of publications, researchers and institutions
- [CORE](https://core.ac.uk): open-access articles and institutional repositories
- [DART-Europe](https://www.dart-europe.org): European doctoral theses
- [ACL Anthology](https://aclanthology.org): computational linguistics

### Tools used

Lambek itself uses no language model when it runs. AI tools were used to build it:

- **Claude (Anthropic)** wrote a large part of the code, the tests, the helper scripts and the documentation, on the instructions of the author. It was also used for research and for the measurements.
- **Perplexity, Gemini (Google), Qwen (Alibaba) and ChatGPT (OpenAI)** were used for research only.

[readme.so](https://readme.so) helped to set up the sections of this README.

The author chose the goal, the rules Lambek must follow and what went in or stayed out.

## Acknowledgements

Thanks to Joachim Lambek for the grammars, to the authors of Universal Dependencies, WordNet and its national versions, Wikidata, Mozilla Common Voice, Tatoeba and the Leipzig Corpora Collection, and to the Lean community. Every data source and its licence is listed in the `SOURCES.md` files under `engine/Lambek/Data`.

## Author and maintainer

Amin Gharbaoui, [github.com/amingharbaoui](https://github.com/amingharbaoui)
