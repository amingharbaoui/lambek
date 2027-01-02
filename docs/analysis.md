# Analysis: Lambek

| | |
|---|---|
| **Student** | Amin Gharbaoui |
| **Course** | System Automation & Scripting, Erasmus Brussels University of Applied Sciences and Arts |
| **Date** | January 2, 2027 |
| **Version** | 1.1 |
| **Repository** | [github.com/amingharbaoui/lambek](https://github.com/amingharbaoui/lambek) |

This analysis is part of the project for the course *System Automation & Scripting* at Erasmus Brussels University of Applied Sciences and Arts. It follows the project proposal of November 9, 2026, revised on November 20, 2026.

## Summary

Files on Windows and Linux servers are often managed by hand or with loose scripts. One mistake can delete files for good, on several servers at once, without a trace.

This analysis describes that environment, its risks and the six requirements that follow from them. It then gives the reasons for the tools that were kept and for the server planner Lambek uses instead of `Invoke-Command -ThrottleLimit`.

All six requirements are met in the lab. Not tested yet: the network between two physical computers.

## Table of contents

1. [Introduction](#1-introduction)
2. [Existing infrastructure](#2-existing-infrastructure)
3. [SWOT analysis](#3-swot-analysis)
4. [Risk analysis](#4-risk-analysis)
5. [Requirements](#5-requirements)
6. [Tools examined](#6-tools-examined)
7. [Server planner](#7-server-planner)
8. [Evaluation](#8-evaluation)
9. [Changes since the proposal](#9-changes-since-the-proposal)
10. [Limitations](#10-limitations)
11. [Conclusion](#11-conclusion)
12. [Use of AI](#12-use-of-ai)
13. [References](#13-references)

## 1. Introduction

### 1.1 Problem statement

Files are cleaned up, moved and archived server by server. A script is written or copied, checked with `-WhatIf` when someone remembers it, and run in a loop. `Remove-Item` has no trash, and the history of the shell is the only trace.

### 1.2 Target group

Lambek is for users and system administrators who manage files on their PC and on servers, with or without knowledge of PowerShell.

### 1.3 Scope

The analysis covers files on Windows and on Linux with PowerShell 7. Installing software and managing users or permissions are out of scope.

## 2. Existing infrastructure

### 2.1 Overview

The environment has one management PC and servers of both kinds. The lab in Figure 1 rebuilds it with one server of each.

<p align="center">
  <img src="images/infrastructure.svg" alt="The management PC reaches WIN01 over WinRM and LNX01 over SSH. Each server has one endpoint and one folder Lambek may work in." width="85%">
</p>

**Figure 1.** The lab: one management PC, one Windows server and one Linux server.

On January 1, 2027, a third server was added: WIN02, a virtual machine with Windows Server 2025 and its own network address. It has the same endpoint as WIN01.

### 2.2 Windows and Linux compared

One task on both servers takes two protocols, two sign-ins and two ways to limit rights (Table 1).

**Table 1.** Differences between the two kinds of servers.

| | Windows server | Linux server |
|---|---|---|
| Connection | WinRM, port 5985 | SSH, port 22 (2222 in the lab) |
| Sign-in | Windows account | SSH key |
| Default rights | Full session for an administrator | Normal shell for the user |
| Limiting rights | JEA, per role | `ForceCommand` and `sudoers` |
| Paths | `C:\Logs`, case does not matter | `/var/log`, case matters |
| Logs | Windows logs, per server | `journald` or syslog, per server |

PowerShell remoting over SSH does not support JEA (Microsoft, n.d.-b). The protection of Windows can therefore not be reused on Linux.

## 3. SWOT analysis

Table 2 judges the way of working described in Section 1.1.

**Table 2.** SWOT of the existing way of working.

| Aspect | Situation |
|---|---|
| **Strengths** | PowerShell is on every Windows server and supports remoting, JEA and `-WhatIf`. |
| **Weaknesses** | A mistake in a path cannot be undone and leaves no trace. A task on ten servers is ten times the work. The work depends on who can write scripts. |
| **Opportunities** | Anyone can give a request in plain language. JEA limits what a session may do on each server. |
| **Threats** | AI agents that write commands are not deterministic and can invent dangerous ones. A mistake that runs on all servers at once hits everything. |

## 4. Risk analysis

Table 3 turns the weaknesses and threats into risks. Likelihood and impact are estimates by the author.

**Table 3.** Risks, ordered by impact and likelihood.

| ID | Risk | Likelihood | Impact | Measure |
|---|---|---|---|---|
| K1 | A wrong path or filter deletes the wrong files | High | High | Preview, approval and trash |
| K2 | One mistake runs on all servers at once | Medium | High | One server at a time for a high risk |
| K3 | A request is misread | Medium | High | Ask when the reading is not sure enough |
| K4 | Files change between the approval and the run | Low | High | Compare again, and refuse when something changed |
| K5 | A session has more rights than it needs | Medium | Medium | One endpoint per server, with fixed folders |
| K6 | Nobody can prove who did what, and where | High | Medium | One audit log for all servers |

## 5. Requirements

Each requirement answers one or more risks (Table 4).

**Table 4.** Requirements.

| ID | Requirement | Risks |
|---|---|---|
| R1 | The same request always gives the same action, with the same learned data and date | K3 |
| R2 | The user sees beforehand, per server, what will be touched | K1, K4 |
| R3 | A mistake stays limited and can be undone | K1, K2 |
| R4 | Windows and Linux work with the same request | K3 |
| R5 | A server checks each request itself | K5 |
| R6 | Every action can be checked afterwards | K6 |

## 6. Tools examined

Nine tools were examined. Table 5 gives the decision and the requirement behind it.

**Table 5.** Tools examined.

| Tool | Kept | Why | Requirement |
|---|---|---|---|
| Language model (LLM) | No | Not deterministic | R1 |
| Pregroup grammar (Lambek, 1999) | Yes | The same sentence gives the same reading | R1 |
| fastText word vectors (Bojanowski et al., 2017) | No | Measured: "keep" was too close to "delete" (0.70) | R1 |
| Tsetlin machine (Granmo, 2018) | No | Measured twice: more mistakes (9 against 5) | R1 |
| PowerShell remoting with JEA | Yes, on Windows | Limits which commands a session may use | R5 |
| SSH with `ForceCommand` and `sudo` | Yes, on Linux | One fixed endpoint per server, as JEA gives on Windows | R4, R5 |
| `Invoke-Command -ThrottleLimit` | No | Limits the speed, not the damage (Section 7) | R3, R4 |
| Ansible and DSC | No | Describe a wanted state in files, not a request in plain language | - |
| C# through `Add-Type` | Yes | The heavy loops were too slow in PowerShell | - |

## 7. Server planner

`-ThrottleLimit` sets how many connections may be open at once, 32 by default. An error on one computer does not stop the others (Microsoft, n.d.-a). For a deletion, a mistake would then reach every server.

Lambek limits the number of failures instead. Let *L* be the number of servers that may fail:

```text
servers running  <=  L - failures so far + 1
servers that can fail  <=  L + 1
```

*L* depends on the risk of the action. Table 6 compares both on eight servers.

**Table 6.** Servers touched when an action fails on all of eight servers.

| Risk | *L* | Lambek | `-ThrottleLimit` |
|---|---:|---:|---:|
| High (delete) | 0 | 1 | 8 |
| Medium (move) | 2 (a quarter) | at most 3 | 8 |
| Low (show) | no limit | 8, nothing changes | 8, nothing changes |

The planner also handles WinRM and SSH in one queue, and each server compares its files with the approved ones before it runs.

The idea comes from Ansible, with `serial` (Ansible project contributors, n.d.-a) and `max_fail_percentage` (Ansible project contributors, n.d.-b). For a task that changes nothing, `Invoke-Command` is shorter and good enough.

The code is in [`Get-LambekServerAnswer.ps1`](../engine/Lambek/Private/Get-LambekServerAnswer.ps1) and [`Invoke-LambekRemoteRun.ps1`](../engine/Lambek/Private/Invoke-LambekRemoteRun.ps1).

## 8. Evaluation

Table 7 shows how each requirement was checked, and Table 8 gives the measurements.

**Table 7.** Requirements and how they were checked.

| ID | Met by | Checked with |
|---|---|---|
| R1 | Grammar and a fixed list of actions | The CI requires the same answers on Windows and Ubuntu |
| R2 | A preview on every server | Tests with imitated servers, and the lab |
| R3 | The planner and the trash | Tests with imitated servers, and the lab |
| R4 | One queue for WinRM and SSH | The lab, on WIN01 and LNX01 |
| R5 | One endpoint per server, with its own settings | Tests, and the lab |
| R6 | An audit log in which each line holds the hash of the previous one | `Test-LambekAudit` |

**Table 8.** Measurements.

| What was measured | Result | Date |
|---|---:|---|
| Sentences with typos or extra words that caused a new action | 0 of 1,742 | November 2026 |
| Negated sentences ("do not delete...") that caused an action | 0 of 580 | December 30, 2026 |
| Orders of other people: right action found | 98 of 109 | January 2, 2027 |
| Frozen test of 120 sentences: wrong answers | 1 (7 on October 22) | January 2, 2027 |
| Frozen test of 120 sentences: wrong actions | 0 (2 on October 22) | January 2, 2027 |

For 93 of the 98 orders, Lambek asks a question back, because the example names no file.

## 9. Changes since the proposal

Two points differ from the revised proposal (Table 9).

**Table 9.** Changes since the proposal.

| Proposal | Built | Why |
|---|---|---|
| `Invoke-Command` with `-ThrottleLimit` on all servers at once | A planner of its own, over PowerShell remoting and SSH | R3, R4 |
| A code of six characters for every deletion | An approval for a deletion to the trash; a code, the number of files, only for a deletion for good | A deletion to the trash can be undone |

## 10. Limitations

- **Lab.** WIN01 is the management PC itself, LNX01 runs in WSL2 and WIN02 in a virtual machine, all on the same PC. The network between two physical computers is not tested.
- **Folders.** Lambek deletes files, not folders.
- **Language.** An unknown wording gives a question or no answer.
- **General knowledge.** Lambek answered 8 of the 50 questions in the frozen test. This is not part of the MVP.

## 11. Conclusion

The main risk is not a slow script but a mistake that spreads. Lambek therefore previews every risky action, limits how many servers can fail and keeps deleted files in a trash.

The next step is a test on two physical computers.

## 12. Use of AI

Claude (Anthropic) wrote a large part of the code, the tests, the helper scripts and the documentation, on the instructions of the author. It was also used for research, for the measurements and for this analysis. Perplexity, Gemini, Qwen and ChatGPT were used for research only.

The author chose the goal, the rules Lambek must follow and what went in or stayed out.

## 13. References

Ansible project contributors. (n.d.-a). *Controlling playbook execution: Strategies and more*. Ansible Documentation. Retrieved December 30, 2026, from <https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_strategies.html>

Ansible project contributors. (n.d.-b). *Error handling in playbooks*. Ansible Documentation. Retrieved December 30, 2026, from <https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_error_handling.html>

Bojanowski, P., Grave, E., Joulin, A., & Mikolov, T. (2017). Enriching word vectors with subword information. *Transactions of the Association for Computational Linguistics*, *5*, 135–146. <https://doi.org/10.1162/tacl_a_00051>

Granmo, O.-C. (2018). *The Tsetlin machine: A game theoretic bandit driven approach to optimal pattern recognition with propositional logic*. arXiv. <https://doi.org/10.48550/arXiv.1804.01508>

Lambek, J. (1999). Type grammar revisited. In A. Lecomte, F. Lamarche, & G. Perrier (Eds.), *Logical aspects of computational linguistics* (pp. 1–27). Springer. <https://doi.org/10.1007/3-540-48975-4_1>

Microsoft. (n.d.-a). *Invoke-Command*. Microsoft Learn. Retrieved December 30, 2026, from <https://learn.microsoft.com/powershell/module/microsoft.powershell.core/invoke-command>

Microsoft. (n.d.-b). *PowerShell remoting over SSH*. Microsoft Learn. Retrieved December 30, 2026, from <https://learn.microsoft.com/powershell/scripting/security/remoting/ssh-remoting-in-powershell>
