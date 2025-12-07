Parfait — **on va mettre en place Azure Key Vault dans ton pipeline Docker CI/CD**, *exactement* pour ton cas :

> 👉 **Stocker username/password du registry dans Key Vault**
> 👉 Les récupérer automatiquement dans Azure DevOps
> 👉 Les utiliser pour le `docker login` dans ton pipeline

Et je vais te donner **toutes les étapes précises, de A → Z**, côté Azure Key Vault, Azure DevOps, et YAML.

---

# 🟦 🎯 **Objectif**

## Table of Contents

<details>

   <summary>Contents</summary>

   1. [Puis :](#puis-)
   1. [🔹 Ajouter un tag `latest` + tag GIT SHA ?](#-ajouter-un-tag-latest--tag-git-sha-)
   1. [🔹 Ajouter un scan Trivy ou Snyk ?](#-ajouter-un-scan-trivy-ou-snyk-)
   1. [🔹 Ajouter une étape de déploiement en DEV/STAGING/PROD ?](#-ajouter-une-tape-de-dploiement-en-devstagingprod-)
   1. [🔹 Ajouter un push vers Azure Container Registry (ACR) ?](#-ajouter-un-push-vers-azure-container-registry-acr-)

</details>

Tu veux un pipeline Azure DevOps qui :

1. Build le WAR
2. Build l’image Docker
3. Récupère **username/password du registry** depuis **Azure Key Vault**
4. Push l’image au registry

👉 Voici **les étapes complètes**, sans rien oublier.

---

# 🟩 1️⃣ **Créer ou utiliser un Azure Key Vault**

```
az keyvault create -n myKeyVault -g myResourceGroup
```

---

# 🟩 2️⃣ **Ajouter tes secrets dans Key Vault**

Tu dois ajouter :

| Secret name        | Value                         |
| ------------------ | ----------------------------- |
| `docker-username`  | ton username ACR / Docker Hub |
| `docker-password`  | ton mot de passe / token      |
| `docker-registry`  | ex : `myregistry.azurecr.io`  |
| `docker-repo-name` | nom du repo : `petclinic`     |

Commandes Azure CLI :

```bash
az keyvault secret set --vault-name myKeyVault --name docker-username --value "myUser"
az keyvault secret set --vault-name myKeyVault --name docker-password --value "myPassword"
az keyvault secret set --vault-name myKeyVault --name docker-registry --value "myregistry.azurecr.io"
az keyvault secret set --vault-name myKeyVault --name docker-repo-name --value "petclinic"
```

---

# 🟩 3️⃣ **Donner à Azure DevOps le droit de lire Key Vault**

Dans Key Vault → Access Policies :

1. **Add Access Policy**
2. Permissions → **Secret → Get, List**
3. Principal → choisir ton **Azure DevOps service principal**
4. Save

⚠️ Très important : sinon Azure DevOps ne peut PAS récupérer les secrets !

---

# 🟩 4️⃣ **Créer un Variable Group dans Azure DevOps**

👉 Azure DevOps → Pipelines → **Library** → **+ Variable group**

Nom :

```
kv-docker
```

### Puis :

✔ Activer **"Link secrets from Azure Key Vault"**
✔ Choisir ton Key Vault
✔ Importer : `docker-username`, `docker-password`, etc.

Quand c’est bon, tu verras :

```
docker-username   (key vault)
docker-password   (key vault)
docker-registry   (key vault)
docker-repo-name  (key vault)
```

🎉 Ton Vault est maintenant lié à ton pipeline.

---

# 🟩 5️⃣ **Pipeline YAML complet (avec Key Vault) – VERSION FINALISÉE**

Voici **le pipeline final**, propre, PRO, et testable immédiatement :

```yaml
trigger:
  - main

# 🔐 Charger les secrets depuis Azure Key Vault (via Variable Group)
variables:
- group: kv-docker

pool:
  vmImage: ubuntu-latest

stages:

# =============================================================
#                      CI : Build + Tests
# =============================================================
- stage: CI
  displayName: "Build & Test PetClinic WAR"
  jobs:
  - job: Build
    displayName: "Maven Build + Unit Tests"

    steps:
    - checkout: self

    - task: UseJavaVersion@1
      inputs:
        versionSpec: '17'

    - script: |
        echo "===== Running Maven build ====="
        mvn -B clean package
        echo "===== Running Unit Tests ====="
        mvn test
      displayName: "Maven Build & Tests"

    - task: PublishPipelineArtifact@1
      inputs:
        targetPath: "$(System.DefaultWorkingDirectory)/target"
        artifactName: "warArtifact"
      displayName: "Publish WAR"


# =============================================================
#                  CD : Docker Build & Push
# =============================================================
- stage: DOCKER
  displayName: "Docker Build & Push"
  dependsOn: CI

  jobs:
  - job: DockerImage
    displayName: "Build and Push Docker Image"

    steps:

    # Télécharger le WAR produit en CI
    - task: DownloadPipelineArtifact@2
      inputs:
        artifactName: warArtifact
        targetPath: "$(Pipeline.Workspace)/war"

    - script: |
        echo "===== WAR FILE LIST ====="
        ls -l $(Pipeline.Workspace)/war
      displayName: "List WAR"

    # Copier le WAR dans le contexte Docker
    - script: |
        cp $(Pipeline.Workspace)/war/*.war .
      displayName: "Copy WAR to Docker context"


    # 🔐 Login Docker avec Key Vault secrets
    - script: |
        echo "$(docker-password)" | docker login \
            $(docker-registry) \
            --username $(docker-username) \
            --password-stdin
      displayName: "Docker Login (via Key Vault)"

    # Build image
    - script: |
        IMAGE_NAME="$(docker-registry)/$(docker-repo-name):$(Build.BuildId)"
        echo "Building image: $IMAGE_NAME"
        docker build -t $IMAGE_NAME .
      displayName: "Docker Build"

    # Push image
    - script: |
        IMAGE_NAME="$(docker-registry)/$(docker-repo-name):$(Build.BuildId)"
        echo "Pushing image: $IMAGE_NAME"
        docker push $IMAGE_NAME
      displayName: "Docker Push"

    - script: |
        echo "Image successfully pushed to:"
        echo "$(docker-registry)/$(docker-repo-name):$(Build.BuildId)"
      displayName: "Show Docker Image Location"
```

---

# 🟦 6️⃣ Vérification : comment savoir que Key Vault fonctionne ?

Dans un job du pipeline, ajoute temporairement :

```yaml
- script: |
    echo "Registry: $(docker-registry)"
  displayName: "Debug Key Vault values"
```

Tu dois voir :

```
Registry: myregistry.azurecr.io
```

❌ Tu ne verras JAMAIS les mots de passe → normal (sécurisé).

---

# 🟩 7️⃣ Résultat

Ton pipeline :

✔ Récupère les secrets **automatiquement depuis Azure Key Vault**
✔ Build le WAR
✔ Build l’image Docker
✔ Se connecte à Docker Hub / ACR
✔ Push de l’image avec tag automatique
✔ Pipeline propre, sécurisé, industriel

---

# 🟦 Souhaites-tu maintenant :

### 🔹 Ajouter un tag `latest` + tag GIT SHA ?

### 🔹 Ajouter un scan Trivy ou Snyk ?

### 🔹 Ajouter une étape de déploiement en DEV/STAGING/PROD ?

### 🔹 Ajouter un push vers Azure Container Registry (ACR) ?

Je peux te générer une version **production-grade**.
