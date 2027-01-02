# Lambek

**Lambek is a symbolic artificial intelligence. It reads plain language with grammar, reasons with logic, acts safely on files and servers, and can show why it answers what it answers. It uses no language model.**

```text
delete the .log files older than 30 days in D:\Logs
```

Lambek reads this sentence as one action. It shows the files that would be deleted, waits for approval, moves them to its trash and records what it did. When a sentence is not clear, it asks. When it does not know, it says so.

Lambek is a student project for the course *System Automation & Scripting* at Erasmus Brussels University of Applied Sciences and Arts.

## The goal

Lambek should let anyone manage files and servers in their own words, in any language.

It should learn from public data and keep only what it can check. Every answer should say where it comes from, and the same request should always give the same result.

Lambek 0.13.0 is a first step. [Status and limitations](#status-and-limitations) says what is still missing.

## Why the name

The name comes from Joachim Lambek (1922-2014), a mathematician who described grammar with algebra. Lambek reads sentences with his type grammar (Lambek, 1958) and his pregroups (Lambek, 1999, 2001).

## Table of contents

- [The goal](#the-goal)
- [Why the name](#why-the-name)
- [Why not a language model](#why-not-a-language-model)
- [How it works](#how-it-works)
- [What Lambek can do](#what-lambek-can-do)
- [Results](#results)
- [Parameters](#parameters)
- [Languages](#languages)
- [Analysis and technical choices](#analysis-and-technical-choices)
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

A language model can invent a command, and it can answer the same sentence in two ways. That is a risk when the command deletes files on a server.

In Lambek every step is a rule or a measured score, so a reading can be followed and repeated.

## How it works

Lambek works in five steps. Figure 1 shows the first one on a real request: the types of its words in part (a), and the chart that checks them in part (b).

<p align="center">
  <img src="docs/images/reading.svg" alt="Two panels. Left, arcs join the types of the words that cancel. Right, a chart shows how many types are left over in every piece of the sentence." width="100%">
</p>

**Figure 1.** How Lambek reads a request. **(a)** Every word gets one or more types; each arc joins two that cancel. Only *s* is left, so the words form a sentence. **(b)** The chart Lambek fills to find this: each cell is a piece of the sentence, and its color says how many types are left over in it. The dots are the seven pairs of part (a). The outlined cell is the whole sentence, with one type left.

### 1. Reading

Every word gets one or more types. `a^l` waits for an `a` on its right, `a^r` for an `a` on its left, and the pair cancels:

```text
a^l . a  <=  1          a . a^r  <=  1
```

The words form a sentence when only `s` is left. "Generate" has the type `s . a^l` and "function" the type `a`, so "generate a function" is a sentence:

```text
(s . a^l) . a  =  s . (a^l . a)  <=  s . 1  =  s
```

The types of the words of an action ("delete", "file", "in") are written in its pack.

### 2. Knowing

What Lambek may conclude is written as Datalog rules, in `engine/Lambek/Data/knowledge.dl`:

```text
inside(X, Z)  :-  inside(X, Y), inside(Y, Z).
```

Told that Lyon is in France and France is in Europe, Lambek concludes that Lyon is in Europe, and says which facts it used. Facts come from the user and from Wikidata (Vrandečić & Krötzsch, 2014).

### 3. Proving

A proof can be written as a theorem for Lean 4 (de Moura & Ullrich, 2021), a proof assistant that shares no code with Lambek. Lean must prove the conclusion from the premises, and must fail to prove its opposite. The CI checks this on every commit.

### 4. Learning

Lambek learns the forms of words from the Universal Dependencies treebanks (de Marneffe et al., 2021), the shapes of sentences with a Kneser-Ney model, and words and meanings from open dictionaries such as WordNet (Miller, 1995). See [Parameters](#parameters).

### 5. Deciding

The riskier an action is, the surer Lambek must be of its reading.

| Risk | How sure Lambek must be | Before it runs |
|---|---|---|
| Low (show, create a folder) | 50% | Nothing |
| Medium (copy, move, rename, restore) | 80% | A preview and an approval |
| High (delete, free disk space) | 95% | A preview and an approval |

A deletion goes to Lambek's trash. One that cannot be undone also asks for a code: the number of items it would remove.

An approval is valid for 15 minutes, for that plan only.

Lambek only reads and changes files in the folders you give it.

Every step goes into an audit log in which each line holds the hash of the previous one, so a later change can be detected.

## What Lambek can do

| Kind | Examples | Status |
|---|---|---|
| **Do things on a computer** | show, copy, move, rename, restore and delete files; free disk space; see disks, services, processes, the system log | Works |
| **Write code** | generate the skeleton of a script, function, class, module or test in PowerShell, Python, JavaScript, C#, Rust or Bash; turn a plan on files into a full script | Works |
| **Answer questions** | questions about what it was told, with the proof; questions about the world, from Wikidata | Partly: most hard questions about the world get no answer |
| **Several machines at once** | the same request on several servers, previewed for each one | Works |
| **Several languages** | the same action on files from a request in seven languages | Works for simple requests |
| **New domains** | a new domain is a data file; `tools/New-LambekPack.ps1` builds one from a PowerShell module | Works, first domains only |

## Results

The benchmarks mix two kinds of sentences, counted apart: those Lambek must act on or answer, and those it must leave alone, because it cannot do them or because nothing is asked. When Lambek asks or says it does not know, that counts as no answer, not as a wrong one. Figure 2 shows the results in part (a) and the reading time in part (b). Table 1 gives the same results in numbers.

<p align="center">
  <img src="docs/images/results.svg" alt="Two panels. Left, the share of sentences handled right for five benchmarks, with 95 percent intervals. Right, the reading time against the number of words." width="100%">
</p>

**Figure 2.** Results of Lambek 0.13.0 on January 2, 2027. **(a)** Share of the sentences handled right, for those Lambek must act on or answer and those it must leave alone; the bars are 95% confidence intervals. **(b)** Time to read a sentence against its length, for 876 sentences, on a Linux machine with two cores; the dashed line is the trend and *r* its correlation.

**Table 1.** Results of Lambek 0.13.0 on January 2, 2027.

<!-- results -->
| Benchmark | Lambek is right when it... | Sentences | Right | No answer | Wrong | Wrong at most |
|---|---|---:|---:|---:|---:|---:|
| Orders (tldr-pages, OASST2) | finds the right action (93 times with a question back, because these examples name no file) | 109 | 98 (90%) | 11 | 0 | 2.8% |
| Orders (tldr-pages, OASST2) | does nothing when no action is asked | 65 | 65 (100%) | - | 0 | 4.6% |
| Conversations (written for this project) | gives the expected answer or action | 196 | 188 (96%) | 8 | 0 | 1.6% |
| Conversations (written for this project) | says it cannot | 25 | 25 (100%) | - | 0 | 11.3% |
| Real questions (MASSIVE, Mintaka) | gives the expected answer | 48 | 10 (21%) | 38 | 0 | 6.1% |
| Real questions (MASSIVE, Mintaka) | says it cannot | 102 | 102 (100%) | - | 0 | 2.9% |
| Outside its domain (MASSIVE) | says it cannot | 505 | 502 (99%) | - | 3 | 1.6% |
| World questions (Mintaka, six languages) | gives the expected answer | 480 | 12 (3%) | 466 | 2 | 1.4% |
<!-- /results -->

"Wrong at most" is the highest rate of wrong answers these counts still allow, with 95% confidence.

These are working sets: they are also read to find and correct mistakes.

The frozen test is only measured: 120 real sentences, 50 to answer and 70 to leave alone. On January 2, 2027, Lambek 0.13.0 answered 8 of the 50 and left 69 of the 70 alone, with 1 wrong answer, the same as on December 15, 2026. On October 22, 2026, it gave 7 wrong answers.

The sentences come from MASSIVE (FitzGerald et al., 2023), Mintaka (Sen et al., 2022), tldr-pages and OASST2; the conversations were written for this project.

## Parameters

A parameter is a number that Lambek calculated from examples; nobody typed it in. Most of them are weights: how much one clue counts for one answer.

Take the clue "the word ends in *-ing*". In the English model it has a weight of +17.31 for "verb, present participle", +2.45 for "noun, singular" and -5.19 for "verb, infinitive". Lambek adds the weights of all the clues of a word and keeps the class with the highest sum. Each of these three numbers is one parameter.

Facts and rules are not parameters. "Paris is the capital of France" is a fact: Lambek keeps it as a line of text in a file read from Wikidata, so it can be read, checked, corrected or removed. In a language model, such a fact is spread over many parameters and cannot simply be looked up.

<!-- parameters -->
Lambek 0.13.0 has **10,454,852 parameters**, counted on December 31, 2026. Table 2 says what they do, and Figure 3 looks inside those that read words.

**Table 2.** The parameters of Lambek 0.13.0.

| Part | Parameters | What they do | Learned from |
|---|---:|---|---|
| Words, 7 languages | 8,147,741 | Say what each word is in its sentence (noun, verb, plural, past) and its dictionary form | Universal Dependencies |
| Fluency, French and English | 1,684,879 | Say how natural a sentence sounds, to choose between two ways of saying the same answer | Mozilla Common Voice, Europarl |
| Counts, 7 languages | 482,350 | Say how often a word, a form or a meaning was seen, to prefer the usual one | Universal Dependencies, Tatoeba, Leipzig Corpora, Mintaka and others |
| Proposer | 139,882 | Suggest a harmless action when the grammar cannot read a sentence; it never decides | Examples of the packs, varied |
<!-- /parameters -->

<p align="center">
  <img src="docs/images/parameters.svg" alt="Three panels. Left, curves of the share of the total weight carried by the largest weights. Middle, a heat map of the similarity between word classes. Right, the accuracy for seven languages." width="100%">
</p>

**Figure 3.** Inside the weights that read words. **(a)** How the total weight is shared out, from the largest weight to the smallest, for each language. **(b)** How much two word classes look alike to the English model. Dark blue marks classes it had to learn to tell apart, such as *verb* and *aux* ("have" can be both). **(c)** Words read right on the test files of Universal Dependencies (de Marneffe et al., 2021), which Lambek never learned from.

**How they were learned.** Lambek read about three million words labeled by linguists (de Marneffe et al., 2021). Each time it guessed wrong, the weights of the wrong class went down by one and those of the right class went up by one; the averages were kept (an averaged perceptron). They are stored as integers, so the same training gives the same model.

The fluency numbers come from counting which words follow each other.

**What they do not do.** They say what is probable. The grammar decides whether the words form a sentence, and the user approves what is risky.

`tools/Measure-LambekParameters.ps1` counts them. After a change, `tools/Update-LambekReadme.ps1` writes the tables again and `python tools/draw_figures.py` draws the figures.

## Languages

Lambek reads seven languages: English, French, German, Spanish, Dutch, Portuguese and Italian. English and French are the most complete.

A language is data, not code. It needs a file in `engine/Lambek/Data/Languages`, a model of its words in `engine/Lambek/Data/Forms`, and the words of each pack: in `pack.json` for English and French, in the `languages` folder of the pack for the others. The audit pack only reads English and French.

## Analysis and technical choices

The analysis of the infrastructure, the risks, the SWOT and the reasons are in [docs/analysis.md](docs/analysis.md).

| Choice | Instead of | Why |
|---|---|---|
| Lambek's grammar to read a request | A language model | The same sentence gives the same action, with the same learned data and the same date |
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
| PowerShell 7.6 or later, on Windows or Linux | Lambek itself |
| .NET 10 SDK | Optional: it builds the C# parts ahead of time. Without it, the module compiles them on first use. |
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

Simulate the plan to see what would happen, then approve it and run it. The confirmation code is empty here, because the files go to the trash:

```powershell
$simulation = Invoke-LambekPlan -Plan $plan -Simulate
$simulation.Steps.Message
$approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode
Invoke-LambekPlan -Plan $plan -Approval $approval
```

When something is not clear, Lambek asks instead of guessing. Here the status is `NeedsInput`, because Lambek wants to know what "old" means:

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
2. On each server, install PowerShell 7, then the endpoint with `tools/Install-LambekEndpoint.ps1` (Windows) or `tools/Install-LambekLinuxEndpoint.ps1` (Linux).
3. For a Windows server outside your domain, run this once on your PC, as administrator. Windows asks for the password and keeps it:

   ```powershell
   Set-Item WSMan:\localhost\Client\TrustedHosts -Value SERVER01 -Concatenate
   cmdkey /add:SERVER01 /user:SERVER01\Administrator /pass
   ```

4. Name the servers in the request, for example `show the files larger than 1 GB in D:\Logs on all web servers`.

For a high-risk request, Lambek works on one server at a time and stops at the first failure.

The app gives the same steps for each server, under **Connectors > Servers**.

## Desktop app

The app is built with Tauri and calls the same module. It has been tested on Windows.

Download the installer from the [releases](https://github.com/amingharbaoui/lambek/releases): the `.exe` (recommended) or the `.msi`. Install PowerShell 7.6 or later first. The installers are not signed, so Windows may show a warning.

To run the app from the source:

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

The CI runs the tests on Windows and Ubuntu and requires the same fingerprint on both. Another job lets Lean 4 check the proofs.

## Tested on

| System | How | What was tested |
|---|---|---|
| Windows 11 Home 26H2 (build 26300.10253), PowerShell 7.6.11 | By hand | The module and the desktop app |
| Windows and Ubuntu, on GitHub Actions | On every commit | Code analysis, all tests, and the same answers on both |
| WIN01: the same PC, over WinRM to itself | By hand, in the lab | The JEA endpoint: preview, delete, trash |
| LNX01: Kali Linux in WSL2 on that PC, over SSH | By hand, in the lab | The Linux endpoint |
| WIN02: Windows Server 2025 in a virtual machine on that PC, over WinRM | By hand, in the lab | The JEA endpoint: show the disks and the files, preview, delete, trash, restore |

All lab servers run on one computer, so the network between two physical computers has not been tested yet. macOS has not been tested.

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

Everything in [What Lambek can do](#what-lambek-can-do) works in version 0.13.0. These are the limits:

- **Coverage.** Most real questions still get no answer: see [Results](#results).
- **Deletions.** Lambek deletes files, not folders.
- **Languages.** Coverage differs per language. Requests on files have been measured mostly in English, Spanish and Dutch.
- **By hand.** Many words of a language are learned, but the answers and part of the vocabulary are still written by hand.
- **Learning.** Lambek learns words and phrasings from what it executes. The same request gives the same result with the same learned data and the same date. The benchmarks start from an empty data folder.
- **Platforms.** Windows is the most tested system by hand. Linux is covered by the CI and by one lab server. The desktop app has only been tried on Windows.
- **Out of scope.** Software installation, users and permissions.

## Related work

| Project | Approach | Difference with Lambek |
|---|---|---|
| [ShellGPT](https://github.com/TheR1D/shell_gpt), [ai-shell](https://github.com/BuilderIO/ai-shell) and similar tools | A large language model turns a sentence into a shell command | The command is generated by the model, so it can vary and cannot be proven. Lambek only runs actions from its own list. |
| [Grammatical Framework](https://www.grammaticalframework.org/) | A programming language for multilingual grammars, used for controlled languages and translation | Grammars are written in GF's own language. Lambek also uses grammar, and learns words and forms from open data. |
| [DisCoPy](https://github.com/discopy/discopy) | A Python library for computing with string diagrams, used for compositional models of language | A research library. Lambek is an application that acts on a system. |

## Getting help

Open an [issue](https://github.com/amingharbaoui/lambek/issues) with the input, the expected result and the actual result.

## Contributing

Suggestions and bug reports are welcome as issues. The code is not open for reuse; see [License](#license).

## Roadmap

- Read a sentence faster.
- Offer real choices when something is missing: a folder, a file, a server or a date.
- Answer more questions, and read more sentences in the seven languages.

## License

All rights reserved. You may read, download and run Lambek to evaluate it or to try it for yourself, not to reuse or sell it. The data keeps its own license. See the [LICENSE](LICENSE) file.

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

Thanks to Joachim Lambek for the grammars, to the authors of Universal Dependencies, WordNet and its national versions, Wikidata, Mozilla Common Voice, Tatoeba and the Leipzig Corpora Collection, and to the Lean community. Every data source and its license is listed in the `SOURCES.md` files under `engine/Lambek/Data`.

## Author and maintainer

Amin Gharbaoui, [github.com/amingharbaoui](https://github.com/amingharbaoui)
