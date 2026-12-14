# devsetgo_lib (dsg_lib)

Written for version 2026.10.24.1. Docs: https://devsetgo.github.io/devsetgo_lib/. Source: https://github.com/devsetgo/devsetgo_lib.

## What it's for

A grab-bag of reusable helpers for Python apps: file/folder helpers (CSV, JSON, text), loguru-based logging setup, calendar, regex and email-validation helpers, FastAPI and Robyn endpoint factories (robots.txt, health, HTTP-code response dicts), and an async SQLAlchemy layer (config, engine/session, CRUD). It is a toolbox, not a framework: import only the pieces you need.

## Recognize it in a project

- PyPI name `devsetgo-lib` (also written `devsetgo_lib`); import name `dsg_lib`.
- Dependency lines such as `devsetgo-lib`, `devsetgo-lib[fastapi]`, `devsetgo-lib[sqlite]`, `devsetgo-lib[postgres]`, `devsetgo-lib[all]`.
- Imports like `from dsg_lib.common_functions import ...`, `from dsg_lib.async_database_functions import ...`, `from dsg_lib.fastapi_functions import ...`.
- Calls to `config_log(...)`, `DBConfig(...)`, `DatabaseOperations(...)`, `create_health_router(...)`.

## Add it to a project

Requires Python >= 3.10. Core dependencies (loguru, email-validator, watchfiles, packaging) come with the base install.

```sh
pip install devsetgo-lib                 # common_functions only
pip install "devsetgo-lib[sqlite]"       # aiosqlite + sqlalchemy + greenlet
pip install "devsetgo-lib[postgres]"     # asyncpg + sqlalchemy + greenlet
pip install "devsetgo-lib[fastapi]"      # fastapi + pydantic[email]
pip install "devsetgo-lib[robyn]"        # robyn
pip install "devsetgo-lib[all]"          # everything below
```

Extras: `sqlite`, `postgres`, `mssql` (aioodbc), `cockroachdb` (asyncpg + sqlalchemy-cockroachdb), `oracle` (oracledb), `mysql` (asyncmy), `fastapi`, `robyn`, `all`. The README calls oracle and mysql experimental. Database extras are needed for `async_database_functions`; web extras for the matching `*_functions` package.

Minimal setup: there is nothing to initialize globally. Import the submodule, call the function (see below).

## Core usage

The top-level `dsg_lib` package does not re-export functions. Always import from the submodule.

### Logging (`dsg_lib.common_functions.logging_config`)

```python
from dsg_lib.common_functions.logging_config import config_log
from loguru import logger

config_log(logging_directory="logs", log_name="app", logging_level="INFO",
           log_rotation="100 MB", log_retention="30 days")
logger.info("started")

config_log(log_to_file=False, log_to_stdout=True, log_serializer=True)  # container style
```

Other parameters: `log_format`, `log_backtrace`, `log_diagnose`, `app_name`, `append_app_name`, `enqueue`, `intercept_standard_logging`, `log_propagate`, `compression`, `log_retention_check_interval`, `intercept_level`, `log_compress_in_background`.

### Files (`file_functions`, async twin `async_file_functions`)

```python
from dsg_lib.common_functions import file_functions, async_file_functions

file_functions.save_json("cfg.json", {"a": 1}, root_folder="/app/data", indent=2)
data = file_functions.open_json("cfg.json", root_folder="/app/data")
file_functions.save_csv("rows.csv", [{"id": 1, "name": "x"}], root_folder="/app/data")
rows = file_functions.open_csv("rows.csv", root_folder="/app/data")  # list of dicts
file_functions.save_text("n.txt", "hello"); file_functions.open_text("n.txt")
file_functions.delete_file("n.txt")

# in async code (same names and signatures, run via asyncio.to_thread)
data = await async_file_functions.open_json("cfg.json", root_folder="/app/data")
```

Also: `append_csv(file_name, data, root_folder, delimiter, quotechar, columns)` and `create_sample_files(file_name, sample_size)`.

### Folders, mover, calendar, email, patterns

```python
from pathlib import Path
from dsg_lib.common_functions import (folder_functions, file_mover, calendar_functions,
                                      email_validation, patterns)

folder_functions.make_folder(Path("/app/data/new"))        # needs a Path, see Gotchas
folder_functions.last_data_files_changed("/app/data")      # (datetime, Path) or (None, None)
folder_functions.get_directory_list("/app/data"); folder_functions.remove_folder("/app/data/new")

calendar_functions.get_month(3)             # "March"
calendar_functions.get_month_number("march")  # 3

r = email_validation.validate_email_address("a@example.com", check_deliverability=False)
if r["valid"]: email = r["email"]
else: print(r["error_type"], r["error"])

patterns.pattern_between_two_char("Hi 'A' and 'B'", "'", "'")["found"]  # ["A", "B"]

# blocks forever unless max_iterations is set
file_mover.process_files_flow("in", "tmp", "done", "*.csv", compress=True)
```

### Async database (`dsg_lib.async_database_functions`)

Three layers: `DBConfig` -> `AsyncDatabase` -> `DatabaseOperations`.

```python
from sqlalchemy import Column, String, insert, select, update, delete
from dsg_lib.async_database_functions import (
    async_database, base_schema, database_config, database_operations)
from dsg_lib.async_database_functions.database_operations import DatabaseErrorResult

db_config = database_config.DBConfig({
    "database_uri": "sqlite+aiosqlite:///app.db", "echo": False, "future": True})
async_db = async_database.AsyncDatabase(db_config)
db_ops = database_operations.DatabaseOperations(async_db)

class User(base_schema.SchemaBaseSQLite, async_db.Base):
    __tablename__ = "users"
    name = Column(String(50))          # mixin adds pkid, date_created, date_updated

async def main():
    await async_db.create_tables()
    await db_ops.execute_one(insert(User).values(name="Ann"))   # "complete"
    res = await db_ops.execute_one(update(User).where(User.name == "Ann").values(name="Bo"),
                                   return_metadata=True)
    users = await db_ops.read_query(select(User))
    one = await db_ops.read_one_record(select(User).where(User.name == "Bo"))  # None if no row
    page = await db_ops.paginate_query(select(User), page=1, page_size=25)
    # page: {"items", "total", "page", "page_size", "pages"}
    if isinstance(users, DatabaseErrorResult):
        print(users["error"], users["details"])
    async with async_db.get_db_session() as session:   # raw AsyncSession when needed
        ...
    await async_db.disconnect()
```

Other `DatabaseOperations` methods: `execute_many(queries, return_results=False)` where `queries` is a list of `(statement, values_or_None)` tuples run in one transaction, `read_multi_query`, `count_query`, `get_columns_details`, `get_primary_keys`, `get_table_names`. Mixins in `base_schema`: `SchemaBaseSQLite`, `SchemaBasePostgres`, `SchemaBaseMySQL`, `SchemaBaseOracle`, `SchemaBaseMSSQL`, `SchemaBaseFirebird`, `SchemaBaseSybase`, `SchemaBaseCockroachDB`.

### FastAPI helpers (`dsg_lib.fastapi_functions`)

```python
from fastapi import Depends, FastAPI
from dsg_lib.fastapi_functions import default_endpoints, http_codes, system_health_endpoints

app = FastAPI()
app.include_router(default_endpoints.create_default_router([{"bot": "Bingbot", "allow": False}]))
app.include_router(
    system_health_endpoints.create_health_router({
        "enable_status_endpoint": True, "enable_uptime_endpoint": True,
        "enable_heapdump_endpoint": True, "heapdump_dependencies": [Depends(my_auth)]}),
    prefix="/api/health", tags=["system-health"])

@app.get("/items/{i}", responses=http_codes.generate_code_dict([404, 422]))
async def get_item(i: int): ...
```

`http_codes` also exports `ALL_HTTP_CODES`, `GET_CODES`, `POST_CODES`, `PUT_CODES`, `PATCH_CODES`, `DELETE_CODES`, `common_codes`.

### Robyn helpers (`dsg_lib.robyn_functions`)

Same three modules and names as the FastAPI package. Factories are `create_default_router(config, prefix="", tags=None)` and `create_health_router(config, prefix="", tags=None)` and return a `SubRouter`. Heapdump is protected through `heapdump_middlewares` (callables returning a `Response` to reject) or `heapdump_auth_required`. Use `generate_code_dict(codes, description_only=True)` for Robyn `responses=`.

## Gotchas

- No top-level re-exports: `from dsg_lib import file_functions` fails. The README's usage snippet imports from `devsetgo_lib...` and omits `import logging`; the import name is `dsg_lib`.
- `root_folder` must be passed identically to `save_*`, `open_*` and `delete_file`. Omitting it silently uses the default `data/<type>` directory. Save adds the `.json`/`.csv`/`.txt` extension if missing; open does not.
- `open_csv` rejects any non-`None` `quotechar` (raises `TypeError`); use `quote_level` ("none"/"minimal"/"all"). `save_csv`/`append_csv` do accept `quotechar`.
- `append_csv` requires the header row in `data[0]` to match the file exactly, unless you pass `columns` and give rows only.
- `folder_functions.make_folder` needs a `pathlib.Path` despite its `str` hint, raises `FileExistsError` if present. `remove_folder` takes a str but only removes empty directories. `get_directory_list` is hinted `List[str]` but returns `Path` objects (immediate subdirectories, relative to the CWD).
- Error models differ: file functions raise; `calendar_functions` returns sentinel strings or `-1`; `validate_email_address` returns `{"valid": False, ...}` and only raises `ValueError` for a bad `dns_type`; `DatabaseOperations` returns `DatabaseErrorResult` (a `dict` subclass with `error`/`details`) instead of raising. Check with `isinstance(result, DatabaseErrorResult)`, not `try/except`.
- `validate_email_address` defaults to `check_deliverability=True` (real DNS lookup); pass `False` in tests. `allow_display_name` is a no-op.
- Deprecated (emit `DeprecationWarning`): `create_one`, `create_many`, `update_one`, `delete_one`, `delete_many`. Use `execute_one`/`execute_many` with an explicit `insert`/`update`/`delete`.
- `execute_one` returns the string `"complete"` unless `return_metadata=True`. You build SQLAlchemy statements yourself; the library does not construct them.
- `DBConfig` raises a plain `Exception` at construction for keys not allowed for the dialect (for example `pool_size` with SQLite; SQLite allows only `echo`, `future`, `pool_recycle` plus the common keys `connect_args`, `execution_options`, `isolation_level`, `query_cache_size`, `hide_parameters`). The `database_uri` key is required and must use an async driver (`sqlite+aiosqlite`, `postgresql+asyncpg`).
- Pick the `SchemaBase*` mixin matching the real database (SQLite stamps timestamps in Python, others use server defaults). The mixin goes before `async_db.Base` in the bases list; models must use that `Base` to be created by `create_tables()`.
- `config_log()` should be called once at startup. With `intercept_standard_logging=True` (default) it resets handlers on every stdlib logger. At least one of `log_to_file`/`log_to_stdout` must be true. `enqueue` defaults to `False`. Rotation/retention strings are simple (`"100 MB"`, `"30 days"`), no combined units. After setup, log with `from loguru import logger`.
- `file_mover.process_files_flow` never returns unless `max_iterations` is set; run it in a background thread or process.
- Call sync `file_functions` from async handlers only via `async_file_functions`, to avoid blocking the event loop.
- Health router: `/status` and `/uptime` default on; `/heapdump` defaults off, exposes internals and starts `tracemalloc` (slows the process). Always protect it. `create_default_router` only serves `/robots.txt`.
- FastAPI takes `prefix`/`tags` on `include_router`; Robyn's `include_router` takes no prefix, so pass them to the factory.
- Docs say Robyn needs `>=0.87`, while the `robyn` extra pins `>=0.88.0`; follow the extra. In `all`, Robyn is skipped on Python 3.15.
- CHANGELOG.md has no entries; `docs/release-notes.md` is also empty, so the deprecations above come from source.

## Where to look for more

- In-package AI guidance: `python -m dsg_lib.ai_instructions claude` prints a longer, verified guide (add `--write` to put it in `./CLAUDE.md`); in code, `dsg_lib.get_app_instructions("claude")`. Source: `dsg_lib/ai_instructions.py`.
- Docs pages (repo `docs/`): `quickstart.md`, `common_functions/` (`logging.md`, `file_functions.md`, `async_file_functions.md`, `folder_functions.md`, `file_mover.md`, `calendar_functions.md`, `regex.md`), `database/` (`database_configuration.md`, `async_database_setup.md`, `database_operations.md`, `base_schema.md`), `fastapi/`, `robyn/`, `ai_assistant_integration.md`.
- Runnable examples: `examples/` (`database_example.py`, `fastapi_example.py`, `log_example.py`, `robyn_example.py`, `file_monitor.py`, and others).
- Package modules: `dsg_lib/common_functions/`, `dsg_lib/async_database_functions/` (`database_config.py`, `async_database.py`, `database_operations.py`, `base_schema.py`), `dsg_lib/fastapi_functions/`, `dsg_lib/robyn_functions/`, `dsg_lib/web_common/` (framework-neutral `http_codes.py`, `health.py`, `robots.py`).
