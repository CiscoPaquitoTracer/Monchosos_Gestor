// CI/CD de Monchosos (Flutter) en Jenkins. Todo el CI/CD corre aquí: no hay GitHub Actions.
//
// En cada PR: análisis, pruebas, base de datos (si aplica), seguridad, APK debug, PWA y una
//             URL de prueba en Cloudflare Pages.
// En main:    además, la página + PWA en producción (Cloudflare Pages).
// Aquí NO se publica APK: el de Android sale del repo Kotlin (Gestor_Hamburgueseria).
// El resultado llega al PR como el check continuous-integration/jenkins/pr-merge.
//
// Guía: docs/CI_SETUP.md. Ojo: dentro de sh '''…''' NO se usan barras invertidas para
// continuar líneas (rompen el script).
pipeline {
    agent {
        dockerfile {
            filename 'Dockerfile'
            dir 'ci'
            // Socket de Docker del host: la base de datos y Gitleaks corren en contenedores hermanos.
            args '-v /var/run/docker.sock:/var/run/docker.sock --group-add 0'
        }
    }

    environment {
        // Cachés fuera del workspace (así no los revisan dart format ni flutter analyze) y
        // compartidos entre ramas: con un solo ejecutor no hay builds simultáneos.
        CACHES = "${JENKINS_HOME}/caches/monchosos-flutter"
        HOME = "${CACHES}/home"
        PUB_CACHE = "${CACHES}/pub"
        GRADLE_USER_HOME = "${CACHES}/gradle"
        GRADLE_OPTS = '-Dorg.gradle.daemon=false'
        GITLEAKS_IMAGEN = 'zricethezav/gitleaks:v8.30.1'
        WRANGLER_SEND_METRICS = 'false'
        CF_PROYECTO = 'monchosos'
    }

    options {
        timeout(time: 60, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '15'))
        disableConcurrentBuilds()
        timestamps()
    }

    stages {
        stage('Configuración') {
            steps {
                // env.json (ignorado por git): la app no arranca sin él, también en debug.
                // La llave publishable no es secreta (la seguridad la da RLS), pero no se versiona.
                withCredentials([
                    string(credentialsId: 'google-web-client-id', variable: 'GOOGLE_WEB_CLIENT_ID'),
                    string(credentialsId: 'supabase-url', variable: 'SUPABASE_URL'),
                    string(credentialsId: 'supabase-publishable-key', variable: 'SUPABASE_PUBLISHABLE_KEY'),
                ]) {
                    sh '''
                        set -eu
                        mkdir -p "$HOME" "$PUB_CACHE" "$GRADLE_USER_HOME"
                        printf '{"SUPABASE_URL": "%s", "SUPABASE_PUBLISHABLE_KEY": "%s", "GOOGLE_WEB_CLIENT_ID": "%s", "GOOGLE_IOS_CLIENT_ID": ""}' "$SUPABASE_URL" "$SUPABASE_PUBLISHABLE_KEY" "$GOOGLE_WEB_CLIENT_ID" > env.json
                    '''
                }
                // Memoria de Gradle en CI. La plantilla de Flutter (android/gradle.properties) pide
                // -Xmx8G + 4G de metaspace: en Docker Desktop (~5 GB) eso tumba la máquina virtual
                // entera, y con ella a Jenkins. El gradle.properties de GRADLE_USER_HOME tiene prioridad.
                sh '''
                    set -eu
                    printf '%s\\n' 'org.gradle.jvmargs=-Xmx2g -XX:MaxMetaspaceSize=768m -XX:ReservedCodeCacheSize=256m' 'org.gradle.workers.max=2' 'org.gradle.parallel=false' 'kotlin.compiler.execution.strategy=in-process' > "$GRADLE_USER_HOME/gradle.properties"
                '''
                sh 'flutter --version'
            }
        }

        stage('Dependencias') {
            steps {
                sh 'flutter pub get'
            }
        }

        stage('Análisis') {
            steps {
                sh 'dart format --output=none --set-exit-if-changed lib test'
                sh 'flutter analyze'
            }
        }

        stage('Pruebas') {
            steps {
                sh 'flutter test --reporter expanded'
            }
        }

        // Migraciones, linter de la BD y supabase/tests/pruebas.sql en un Postgres de Supabase
        // desechable (ci/base_de_datos.sh). Corre en main, en los PRs a main y cuando cambia supabase/.
        stage('Base de datos') {
            when {
                anyOf {
                    branch 'main'
                    changeRequest target: 'main'
                    changeset 'supabase/**'
                }
            }
            steps {
                sh 'sh ci/base_de_datos.sh probar'
            }
            post {
                always {
                    sh 'sh ci/base_de_datos.sh limpiar'
                }
            }
        }

        stage('Seguridad') {
            steps {
                // Secretos en todo el historial de git. --volumes-from: el contenedor de Gitleaks ve
                // el mismo workspace que este (el workspace no existe como carpeta del host).
                sh 'docker run --rm --volumes-from "$(hostname)" -w "$WORKSPACE" "$GITLEAKS_IMAGEN" detect --source "$WORKSPACE" --no-banner --redact'
                // Configuración insegura en el código Android (manifiesto, red, etc.).
                sh 'mobsfscan --config .mobsf android/'
                // Dependencias de Dart con vulnerabilidades conocidas.
                sh 'osv-scanner scan source --lockfile=pubspec.lock'
            }
        }

        stage('Build Debug') {
            steps {
                sh 'flutter build apk --debug --dart-define-from-file=env.json'
                archiveArtifacts artifacts: 'build/app/outputs/flutter-apk/app-debug.apk', fingerprint: true
            }
        }

        // PWA (iPad, Chromebook y cualquier navegador). Se compila en cada PR para que una versión
        // web rota no pase; la etapa Desplegar web la sube a Cloudflare Pages.
        stage('Build Web') {
            steps {
                sh 'flutter build web --release --base-href /app/ --dart-define-from-file=env.json'
            }
        }

        // Cloudflare Pages (cuenta propia, fuera de GitHub): página de descarga en / y PWA en /app/.
        //   PR-N → URL de prueba https://pr-n.monchosos.pages.dev (para revisarla antes de fusionar)
        //   main → producción   https://monchosos.pages.dev (o el dominio que se le asigne)
        // Mientras no existan las credenciales de Cloudflare se omite y el build queda en verde.
        stage('Desplegar web') {
            when {
                allOf {
                    anyOf {
                        branch 'main'
                        changeRequest()
                    }
                    expression { hayCloudflare() }
                }
            }
            steps {
                withCredentials([
                    string(credentialsId: 'cloudflare-api-token', variable: 'CLOUDFLARE_API_TOKEN'),
                    string(credentialsId: 'cloudflare-account-id', variable: 'CLOUDFLARE_ACCOUNT_ID'),
                ]) {
                    sh 'sh ci/desplegar_web.sh "$BRANCH_NAME"'
                }
            }
        }
    }
}

/** true si las credenciales de Cloudflare existen en Jenkins; si no, lo avisa en el log. */
def hayCloudflare() {
    try {
        withCredentials([string(credentialsId: 'cloudflare-api-token', variable: 'CLOUDFLARE_API_TOKEN')]) { }
        return true
    } catch (err) {
        echo 'Sin la credencial cloudflare-api-token: se omite Desplegar web (ver docs/CI_SETUP.md).'
        return false
    }
}
