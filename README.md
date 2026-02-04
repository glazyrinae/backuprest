# Руководство по настройке PostgreSQL бэкапов с pgBackRest

## 📋 Архитектура системы

```
┌─────────────────────────────────────────────────────────────────────┐
│                     ЛОКАЛЬНАЯ НОДА (Управление)                     │
├─────────────────────────────────────────────────────────────────────┤
│  scripts/pgbackrest/run.sh ──▶ docker-compose ──▶ pgBackRest конт.  │
│         │                              │                    │       │
│         ▼                              ▼                    ▼       │
│  config/nodes/                    SSH Tunnel ───────────────┘       │
│    remote-db/                                                       │
│    pgbackrest.conf                                                  │
└─────────────────────────────────────────┬───────────────────────────┘
                                          │
                                          ▼
┌─────────────────────────────────────────────────────────────────────┐
│                    УДАЛЕННАЯ НОДА (PostgreSQL)                      │
├─────────────────────────────────────────────────────────────────────┤
│  pgBackRest конт. ──▶ PostgreSQL ──▶ WAL архивы                    │
│         │                  │               │                       │
│         └──────────────────┴───────────────┘                       │
└─────────────────────────────────────────┬───────────────────────────┘
                                          │
                                          ▼
┌─────────────────────────────────────────────────────────────────────┐
│                      ХРАНИЛИЩЕ (S3 Cloud)                           │
├─────────────────────────────────────────────────────────────────────┤
│  Бэкапы: 20260204-144200F, 20260204-144656F, ...                   │
│  WAL: 0000000800000000000000A2, 0000000800000000000000A5, ...      │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 🔧 ЧАСТЬ 1: Настройка локальной ноды (управляющий сервер)

### 📂 Шаг 0: Настройка прав доступа

#### SSH права:
```bash
# Создайте папку ssh в корне проекта и
cd path_to_project
mkdir ssh
# Установите владельца для SSH папки
sudo chown -R APP_UID:APP_GID ssh

# Безопасные права для SSH
chmod 700 ssh                    # Только владелец: чтение+запись+выполнение
chmod 600 ssh/id_rsa            # Приватный ключ: только чтение+запись
chmod 600 ssh/config            # Конфиг SSH: только чтение+запись
chmod 600 ssh/known_hosts       # Известные хосты: только чтение+запись
chmod 644 ssh/id_rsa.pub        # Публичный ключ: чтение всем
```

#### Права для логов:
```bash
# Логи pgBackRest
sudo chown -R APP_UID:APP_GID logs
chmod 755 logs  # Владелец: все, остальные: чтение+выполнение
```

### ⚙️ Шаг 1: Настройка окружения

Создайте файл `.env` в корне проекта:
```bash
# Базовые настройки пользователя
APP_UID=1000      # User ID для контейнеров
APP_GID=1000      # Group ID для контейнеров

# Опционально: Telegram уведомления
TELEGRAM_BOT_TOKEN=bot123456:ABC-DEF1234ghIkl-zyx57W2XXXXXXXXXX
TELEGRAM_CHAT_ID=-10012345XXXXX
```

### 🏗️ Шаг 2: Сборка Docker образа

```bash
# Пересобрать образ без кэша
docker compose build --no-cache pgbackrest
```

### 📝 Шаг 3: Создание конфигурации для новой ноды

Создайте файл `config/nodes/ВАША_НОДА/pgbackrest.conf`:

```ini
[global]
# ========== НАСТРОЙКИ ХРАНИЛИЩА S3 ==========
repo1-type=s3                     # Тип хранилища: S3 или S3-совместимое
repo1-path=/pgbackrest            # Путь в бакете для бэкапов
repo1-s3-host=s3.sbps.ru          # Хост S3 сервиса
repo1-s3-endpoint=s3.sbps.ru      # Endpoint API
repo1-s3-region=ru-center-1       # Регион (для российских провайдеров)
repo1-s3-key=ВАШ_ACCESS_KEY       # Access Key ID
repo1-s3-key-secret=ВАШ_SECRET    # Secret Access Key (НИКОГДА в git!)
repo1-s3-bucket=glazyrin          # Имя S3 бакета
repo1-s3-uri-style=path           # Стиль URL: path или virtualhost
repo1-s3-verify-tls=y             # Проверять TLS сертификаты (y/n)

# ========== ПОЛИТИКИ ХРАНЕНИЯ ==========
repo1-retention-diff=4            # Хранить 4 дифф. бэкапа
repo1-retention-archive=4         # Хранить 4 набора WAL архивов

# ========== ПРОИЗВОДИТЕЛЬНОСТЬ ==========
start-fast=y                      # Немедленный старт бэкапа (y/n)
process-max=2                     # Макс. параллельных процессов

# ========== ЛОГИРОВАНИЕ ==========
log-path=/var/log/pgbackrest/ВАША_НОДА  # Путь к логам

[ВАША_НОДА]
# ========== НАСТРОЙКИ POSTGRESQL ==========
repo1-retention-full=4            # Хранить 4 полных бэкапа
pg1-host=91.107.122.245           # IP адрес PostgreSQL сервера
pg1-host-user=blog                # Пользователь для SSH подключения
pg1-host-cmd=docker exec -i КОНТЕЙНЕР_PGBACKREST pgbackrest
pg1-path=/var/lib/postgresql/data # Путь к данным PostgreSQL
pg1-port=5432                     # Порт PostgreSQL
pg1-user=blog                     # Пользователь БД
pg1-database=blog                 # Имя базы данных
```

### ▶️ Шаг 4: Запуск команд

#### Проверка подключения:
```bash
scripts/pgbackrest/run.sh ВАША_НОДА check
```
**Ожидаемый результат:**
```
Container backuprest-pgbackrest-run-2a7894fa6b36 Creating 
Container backuprest-pgbackrest-run-2a7894fa6b36 Created
```

#### Создание полного бэкапа:
```bash
scripts/pgbackrest/run.sh ВАША_НОДА --type=full --log-level-console=info backup
```

**Пример успешного выполнения:**
```
2026-02-04 14:41:58.529 P00   INFO: backup command begin 2.57.0
2026-02-04 14:42:00.242 P00   INFO: execute non-exclusive backup start
2026-02-04 14:43:47.240 P00   INFO: execute non-exclusive backup stop
2026-02-04 14:43:48.948 P00   INFO: full backup size = 31.7MB, file total = 1412
2026-02-04 14:43:48.948 P00   INFO: backup command end: completed successfully
```

---

## 🖥️ ЧАСТЬ 2: Настройка удаленной ноды (сервер PostgreSQL)

### 📦 Шаг 0: Обновление docker-compose.yml

#### 1. Добавьте сервис pgbackrest:
```yaml
pgbackrest:
  build:
    context: ./pgbackrest
    dockerfile: ./DockerpgBackRestfile
    args:
      APP_UID: ${APP_UID:-1001}    # Передача UID из .env
      APP_GID: ${APP_GID:-1001}    # Передача GID из .env
  user: "${APP_UID:-1001}:${APP_GID:-1001}"  # Запуск от правильного пользователя
  environment:
    HOME: /home/pgbackrest          # Домашняя директория
    PGBACKREST_CONFIG_PATH: /etc/pgbackrest  # Путь к конфигам
  depends_on:
    - db                            # Зависит от БД
  volumes:
    - ./pgbackrest/.pgpass:/home/pgbackrest/.pgpass:ro      # Пароли БД
    - ./pgbackrest/config:/etc/pgbackrest                   # Конфиги
    - ./pgbackrest/logs:/var/log/pgbackrest                 # Логи
    - ./deploy/db_data:/var/lib/postgresql/data:rw         # Данные БД
    - ./deploy/socket:/var/run/postgresql:ro               # Сокет PostgreSQL
    - ./pgbackrest/ssh:/home/pgbackrest/.ssh/authorized_keys:ro  # SSH ключи
    - ./tmp_pgbackrest:/tmp/pgbackrest                     # Временные файлы
  command: ["tail", "-f", "/dev/null"]  # Контейнер работает постоянно
```

#### 2. Обновите сервис db (PostgreSQL):
```yaml
db:
  build:
    context: ./deploy
    dockerfile: ./Dockerfile.postgres
    args:
      APP_UID: ${APP_UID:-1001}
      APP_GID: ${APP_GID:-1001}
  volumes:
    # ... существующие volumes ...
    - ./deploy/socket:/var/run/postgresql      # Для доступа к сокету
    - ./pgbackrest/config:/etc/pgbackrest      # Общие конфиги
    - ./pgbackrest/logs:/var/log/pgbackrest    # Общие логи
    - ./tmp_pgbackrest:/tmp/pgbackrest         # Общий temp
  environment:
    # ... существующие переменные ...
    PGDATA: /var/lib/postgresql/data           # Путь к данным
```

### 🔑 Шаг 1: Настройка SSH доступа

```bash
# Скопируйте публичный ключ с локальной ноды
cp ssh/id_rsa.pub pgbackrest/ssh/authorized_keys

# Установите безопасные права
chmod 700 pgbackrest/ssh                    # 700: только владелец
chmod 600 pgbackrest/ssh/authorized_keys    # 600: приватный доступ
```

### 📄 Шаг 2: Копирование конфигурации

```bash
# Скопируйте конфиг с локальной ноды
cp config/nodes/ВАША_НОДА/pgbackrest.conf pgbackrest/config/pgbackrest.conf
```

### ⚙️ Шаг 3: Настройка PostgreSQL

#### Отредактируйте `postgresql.conf`:
```ini
# Включение архивации WAL
archive_mode = on

# Команда для отправки WAL в pgBackRest
archive_command = 'pgbackrest --stanza=ВАША_НОДА archive-push %p'
```

#### Перезапустите PostgreSQL:
```bash
docker compose restart db
```

### 🏁 Шаг 4: Инициализация stanza

```bash
# Создание stanza (структуры для бэкапов)
docker compose exec pgbackrest pgbackrest \
  --stanza=ВАША_НОДА \
  --log-level-console=info \
  stanza-create
```

**Пример успешного выполнения:**
```
2026-02-04 15:18:18.215 P00   INFO: stanza-create command begin 2.57.0
2026-02-04 15:18:18.230 P00   INFO: stanza-create for stanza 'ВАША_НОДА' on repo1
2026-02-04 15:18:18.346 P00   INFO: stanza 'ВАША_НОДА' already exists on repo1 and is valid
2026-02-04 15:18:18.346 P00   INFO: stanza-create command end: completed successfully (135ms)
```

### 🔍 Шаг 5: Проверка конфигурации

```bash
# Просмотр информации о бэкапах
docker compose exec pgbackrest pgbackrest --stanza=ВАША_НОДА info
```

**Пример вывода:**
```
stanza: ВАША_НОДА
    status: ok
    cipher: none

    db (current)
        wal archive min/max (15): 000000010000000000000001/0000000800000000000000A6

        full backup: 20260204-144200F
            timestamp start/stop: 2026-02-04 14:42:00+00 / 2026-02-04 14:43:47+00
            database size: 31.7MB, database backup size: 31.7MB
            repo1: backup set size: 4.1MB, backup size: 4.1MB
```

---

## 🛠️ ЧАСТЬ 3: Восстановление из бэкапа

### 🔄 Процесс восстановления:
```mermaid
graph TD
    A[Остановить БД] --> B[Выполнить restore]
    B --> C[Проверить логи]
    C --> D[Запустить БД]
    D --> E[Проверить данные]
```

### 📋 Шаги восстановления:

#### 1. Остановка базы данных:
```bash
docker compose stop db
```

#### 2. Восстановление данных:
```bash
docker compose exec pgbackrest pgbackrest \
  --stanza=ВАША_НОДА \
  --log-level-console=info \
  --type=full \
  restore
```

#### 3. Запуск базы данных:
```bash
docker compose start db
```

---

## 📊 Основные команды управления

### Управление бэкапами:
| Команда | Описание | Пример |
|---------|----------|--------|
| `check` | Проверка подключения | `scripts/pgbackrest/run.sh нода check` |
| `backup` | Создание бэкапа | `scripts/pgbackrest/run.sh нода --type=full backup` |
| `info` | Информация о бэкапах | `scripts/pgbackrest/run.sh нода info` |
| `expire` | Очистка старых бэкапов | `scripts/pgbackrest/run.sh нода expire` |

### Типы бэкапов:
- `--type=full` - Полный бэкап (все данные)
- `--type=diff` - Дифференциальный (изменения с последнего full)
- `--type=incr` - Инкрементальный (изменения с последнего любого бэкапа)

### Уровни логирования:
- `--log-level-console=error` - Только ошибки
- `--log-level-console=warn` - Предупреждения и ошибки
- `--log-level-console=info` **(рекомендуется)** - Основная информация
- `--log-level-console=debug` - Детальная отладка

---

## 🗂️ Структура проекта

```
.
├── scripts/
│   └── pgbackrest/
│       └── run.sh                    # Основной скрипт управления
├── config/
│   └── nodes/                        # Конфигурации нод
│       └── ВАША_НОДА/
│           └── pgbackrest.conf       # Конфиг ноды
├── ssh/                              # SSH ключи локальной ноды
│   ├── id_rsa                        # Приватный ключ (600)
│   ├── id_rsa.pub                    # Публичный ключ (644)
│   ├── config                        # SSH конфиг (600)
│   └── known_hosts                   # Известные хосты (600)
├── logs/                             # Логи бэкапов (755)
├── pgbackrest/                       # Для удаленной ноды
│   ├── config/
│   │   └── pgbackrest.conf          # Конфиг pgBackRest
│   ├── ssh/
│   │   └── authorized_keys          # SSH ключи для доступа (600)
│   └── logs/                        # Логи удаленной ноды
├── deploy/                          # Конфигурация БД
│   └── Dockerfile.postgres          # Dockerfile PostgreSQL
├── .env                            # Переменные окружения
└── docker-compose.yml              # Docker Compose конфиг
```

---

## ⚠️ Важные замечания

### Безопасность:
1. **SSH ключи**: Никогда не коммитьте приватные ключи в Git
2. **S3 секреты**: Храните в переменных окружения, а не в конфигах
3. **Права доступа**: Следуйте принципу минимальных привилегий

### Производительность:
1. `process-max=2` - Начинайте с 2 процессов, увеличивайте при необходимости
2. `start-fast=y` - Для маленьких БД, для больших можно установить `n`
3. Частота бэкапов: Full - раз в неделю, Diff - ежедневно, Incr - ежечасно

### Мониторинг:
1. Проверяйте логи: `tail -f logs/ВАША_НОДА/backup.log`
2. Настройте Telegram уведомления при сбоях
3. Регулярно проверяйте `pgbackrest info` на наличие ошибок

---

## 🔧 Устранение проблем

### Распространенные ошибки:

#### 1. Ошибки SSH:
```bash
# Проверьте подключение
ssh -i ssh/id_rsa blog@91.107.122.245

# Проверьте права
ls -la ssh/
```

#### 2. Ошибки S3:
```bash
# Проверьте доступ к S3
aws s3 ls s3://glazyrin/pgbackrest/ --endpoint-url https://s3.sbps.ru
```

#### 3. Ошибки PostgreSQL:
```bash
# Проверьте archive_mode
docker compose exec db psql -U postgres -c "SHOW archive_mode;"
```

#### 4. Ошибки pgBackRest:
```bash
# Детальные логи
scripts/pgbackrest/run.sh ВАША_НОДА --log-level-console=debug check
```

---

### Полезные команды для диагностики:
```bash
# Проверка всех компонентов
./check-system.sh ВАША_НОДА

# Просмотр логов в реальном времени
tail -f logs/ВАША_НОДА/*.log

# Проверка дискового пространства
docker compose exec db df -h /var/lib/postgresql/data
```

---