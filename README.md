# ssh-config-composer

OpenSSH configs drift when every host block lives in a different file. This tool
reads a TOML source with an explicit fragment order and writes one deterministic
config that can be reviewed before it reaches `~/.ssh/config`.

## Behavior

- Reads `order` first and emits fragments in that exact sequence.
- Each `[fragments.NAME]` table becomes a commented block in the output.
- Values are written as `Key value`; surrounding TOML quotes are removed.
- Rejects an `order` entry that has no matching fragment table.
- Rejects a fragment without a `Host` key.
- `--check` validates without writing; `--json` prints the parsed inventory.
- The output is stable: repeated runs over the same source are byte-identical.

## Usage

```sh
bin/ssh-config-build --config conf/hosts.toml --output build/ssh_config
bin/ssh-config-build --config conf/hosts.toml --check
```

Minimal source shape:

```toml
order = ['base', 'work']

[fragments.base]
Host = '*'
ServerAliveInterval = 30

[fragments.work]
Host = 'git-work'
User = 'deploy'
```

## Caveats

- The parser supports flat `[fragments.NAME]` tables, not nested TOML values.
- Inline `#` starts a comment, so avoid literal hashes in values.
- Include directives are represented by fragment order, not emitted `Include`
  lines; the generated file is intended to stand alone.
- `--check` prints an ok line to stdout and exits non-zero on parse errors.
- JSON output follows `schema/hosts.schema.json` for inventory tooling.

## Tests

```sh
tests/run-tests.sh
```
