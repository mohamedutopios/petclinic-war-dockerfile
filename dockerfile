# ================================
#   STAGE 1 : BUILD MAVEN
# ================================
FROM maven:3.9.6-eclipse-temurin-17 AS build

WORKDIR /app

# Copier pom.xml + télécharger dépendances
COPY pom.xml .
RUN mvn -ntp dependency:go-offline

# Copier le code source
COPY src ./src

# Construire le WAR
RUN mvn clean package -DskipTests

# ================================
#   STAGE 2 : RUNTIME SPRING BOOT
# ================================
FROM eclipse-temurin:17-jdk

WORKDIR /app

# Copier le WAR généré dans le stage précédent
COPY --from=build /app/target/*.war app.war

EXPOSE 8080

ENTRYPOINT ["java", "-jar", "app.war"]
