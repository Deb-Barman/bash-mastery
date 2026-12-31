<div align="center">

# 🐚 Bash Mastery

### From your first `echo` to building an AI agent in Bash

![Lessons](https://img.shields.io/badge/Lessons-50-2ea44f?style=for-the-badge)
![Levels](https://img.shields.io/badge/Levels-11-8957e5?style=for-the-badge)
![Bash](https://img.shields.io/badge/Bash-4%2B-121011?style=for-the-badge&logo=gnubash&logoColor=white)
[![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](/LICENSE)

**[🚀 Quick Start](#-quick-start)** · **[🗺️ Roadmap](#️-roadmap)** · **[📚 All Lessons](/Bash-for-beginner/README.md)** · **[🤖 Capstone](#-capstone-mini-claude)**

</div>

---

## ✨ Why this course

- **Beginner friendly.** Starts with `pwd` and `ls`. No scripting experience needed.
- **Learn by doing.** Every lesson has a runnable script, experiments and exercises with answers.
- **Goes deep.** Shell internals, DevOps, testing, security and performance.
- **Ends with a real project.** You build `mini-claude`, a small coding agent.

## 🚀 Quick Start

```bash
git clone https://github.com/Deb-Barman/bash-mastery.git
cd bash-mastery/Bash-for-beginner/lesson-01
bash Code.sh
```

Then open [**Lesson 1**](/Bash-for-beginner/lesson-01/Lesson-1.md) and follow along.

## 🗺️ Roadmap

About **66 hours** in total. One lesson a day is a great pace.

```mermaid
flowchart TD
    A["🌱 Foundations<br/>Lessons 1–8"] --> B["📝 Scripting & Automation<br/>Lessons 9–24"]
    B --> C["⚙️ Deep Skills & Engineering<br/>Lessons 25–47"]
    C --> D["🤖 AI-Era Mastery<br/>Lessons 48–50"]
```

| Level | Name | Lessons | You will |
|:--|:--|:-:|:--|
| 🟢 **1** | [Survival](/Bash-for-beginner/README.md#level-1) | 1–4 | Move around the terminal |
| 🟡 **2** | [Power Tools](/Bash-for-beginner/README.md#level-2) | 5–8 | Combine commands |
| 🟠 **3** | [Real Scripting](/Bash-for-beginner/README.md#level-3) | 9–14 | Write programs |
| 🔴 **4** | [Professional](/Bash-for-beginner/README.md#level-4) | 15–19 | Write safe, clean code |
| 🟣 **5** | [Automation](/Bash-for-beginner/README.md#level-5) | 20–22 | Stop doing manual work |
| ⚫ **6** | [Claude Level](/Bash-for-beginner/README.md#level-6) | 23–24 | Build real tools |
| ⚙️ **7** | [Shell Internals](/Bash-for-beginner/README.md#level-7) | 25–30 | Understand how Bash thinks |
| 🧙 **8** | [Data & Text Wizardry](/Bash-for-beginner/README.md#level-8) | 31–36 | Reshape any data |
| 🐳 **9** | [Systems & DevOps](/Bash-for-beginner/README.md#level-9) | 37–42 | Run real machines |
| 🏗️ **10** | [Engineering](/Bash-for-beginner/README.md#level-10) | 43–47 | Ship tested, secure projects |
| 🤖 **11** | [AI-Era Mastery](/Bash-for-beginner/README.md#level-11) | 48–50 | Build an AI agent |

## 🔁 How to study

Each lesson folder holds four files:

| Step | File | What you do |
|:-:|:--|:--|
| 1️⃣ | `Lesson-N.md` | **Read** and type the examples yourself |
| 2️⃣ | `Code.sh` | **Run** the script |
| 3️⃣ | `Code.md` | **Break it** with the experiments |
| 4️⃣ | `Resources.md` | **Practise** before opening the answers |

## 🤖 Capstone: mini-claude

A small agent written in Bash, with a little Python for JSON. The model asks for a tool, your script checks the request, runs it and sends back the result.

```mermaid
flowchart TD
    U["👤 Your task"] --> M["🐚 mini-claude"]
    M <--> API["🧠 Model API"]
    M --> S{"🛡️ Safety checks"}
    S --> T["🔧 List · Read · Search · Write · Run"]
    T --> M
```

Run its offline tests (no API key, no cost):

```bash
cd bash-mastery/Bash-for-beginner/lesson-50/mini-claude
chmod +x bin/mini-claude install.sh release.sh
bash tests/run-tests.sh
```

To use it with a real model you need your own Anthropic API key, and usage is billed. See the [mini-claude guide](/Bash-for-beginner/lesson-50/mini-claude/README.md).

## 📂 Project Structure

```text
bash-mastery/
├── .github/
│   ├── README.md              # This page
│   └── workflows/             # GitHub Actions
├── Bash-for-beginner/
│   ├── README.md              # Full lesson index
│   ├── LESSON.md              # Roadmap for Lessons 1–24
│   ├── lesson-01/
│   │   ├── Lesson-1.md
│   │   ├── Code.md
│   │   ├── Code.sh
│   │   └── Resources.md
│   ├── ...
│   └── lesson-50/
│       └── mini-claude/       # Capstone project
└── LICENSE
```

## 🧰 Requirements

| | |
|:--|:--|
| **System** | Linux, macOS, WSL or Git Bash. Termux works for most lessons |
| **Bash** | Any version for Lessons 1–14, 4+ from Lesson 15, **5.1+ recommended** |
| **Optional tools** | `git`, `curl`, `jq`, `python3`, `shellcheck`, `bats`, `gpg`, `ssh`, `docker` |

On macOS:

```bash
brew install bash coreutils gnu-sed grep
```

## 🛡️ Practise safely

> [!IMPORTANT]
> Read a script before you run it, and practise in `~/bash-practice`, never in important folders.

## 📄 License

Released under the [MIT License](/LICENSE) © 2026 [Deb Barman](https://github.com/Deb-Barman).

<div align="center">

**If this course helps you, give the repo a ⭐**

*Automate something every week.*

</div>
