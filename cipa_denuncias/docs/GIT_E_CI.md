# Git: raiz do repositório e GitHub Actions

O workflow em `.github/workflows/ci.yml` **descobre sozinho** onde está o Flutter:

| Layout | Onde fica o `pubspec.yaml` | Exemplo de raiz do `git clone` |
|--------|----------------------------|--------------------------------|
| **Monorepo** | `cipa_denuncias/pubspec.yaml` | Pasta pai que contém `cipa_denuncias/` |
| **Só o app** | `pubspec.yaml` na raiz | A própria pasta `cipa_denuncias` (ou nome do projeto) |

## Onde colocar a pasta `.github`

O GitHub Actions só lê workflows em **`.github` na raiz do repositório remoto** (a mesma pasta que contém `.git` quando você está na branch).

- **Remote = monorepo** (vários projetos, um deles é `cipa_denuncias`):  
  - A raiz do Git é algo como `MasterPalm Cipa/`.  
  - Mantenha **`.github`** nessa raiz (ao lado de `cipa_denuncias/`).  
  - O CI já usa `working-directory` implícito via detecção de `cipa_denuncias/pubspec.yaml`.

- **Remote = só o app Flutter**:  
  - A raiz do Git é a pasta do projeto (onde está `pubspec.yaml`).  
  - **Copie ou mova** a pasta **`.github`** para essa raiz (ao lado de `lib/`, `pubspec.yaml`, etc.).  
  - O CI detecta `pubspec.yaml` na raiz e usa `.` como pasta do app.

## Conferir o que o Git enxerga

Na pasta que você considera raiz do projeto:

```powershell
git rev-parse --show-toplevel
```

O caminho impresso deve ser a pasta que contém **`.git`** e, idealmente, **`.github/workflows/ci.yml`**.

## Criar o repositório remoto (exemplo)

Na **raiz que você escolheu** (monorepo ou só app):

```powershell
git init
git add .
git commit -m "chore: projeto MasterPalm CIPA"
git branch -M main
git remote add origin https://github.com/SEU_USUARIO/SEU_REPO.git
git push -u origin main
```

Depois no GitHub: **Settings → Secrets and variables** se precisar de tokens; o workflow atual não exige segredos para analyze/test/build.

## Se o CI falhar com “pubspec não encontrado”

- Você deu push **sem** a pasta `cipa_denuncias` (só um subconjunto de arquivos), ou  
- A raiz do Git não é nem a do monorepo nem a do app.

Ajuste para que no remoto exista **ou** `pubspec.yaml` na raiz **ou** `cipa_denuncias/pubspec.yaml`.
