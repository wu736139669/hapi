import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { homedir } from 'node:os'

/**
 * Parse a shell-style env file (`export KEY="value"` / `KEY=value` / comments).
 *
 * The runner is spawned with `env: process.env`, so an interactive `hapi runner
 * start` inherits whatever the login shell exported — on a machine that also
 * uses a provider directly, that is the provider's own credentials. The file
 * `~/.hapi/runner.env.local` exists to override exactly that for HAPI-spawned
 * agents; before this loader only the launchd path sourced it, so a runner
 * restarted from a terminal silently lost the overrides.
 *
 * Deliberately small: no command substitution, no unquoted-word concatenation,
 * no `source`. Values may be single- or double-quoted; `export ` is optional;
 * an empty value (`export FOO=`) yields an empty string, which callers rely on
 * (e.g. clearing `ANTHROPIC_AUTH_TOKEN` so the API key is used). `$VAR` and
 * `${VAR}` references are expanded from `baseEnv` and earlier assignments, so
 * `"$HOME/.hapi/x"` survives the trip the way `source` would expand it.
 */
export function parseEnvFile(contents: string, baseEnv: NodeJS.ProcessEnv = process.env): Record<string, string> {
    const env: Record<string, string> = {}
    const lookup = (name: string): string | undefined => env[name] ?? baseEnv[name]
    const expand = (value: string): string => value.replace(
        /\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)/g,
        (_match, braced: string | undefined, bare: string | undefined) => {
            const name = braced ?? bare ?? ''
            return lookup(name) ?? ''
        }
    )
    for (const rawLine of contents.split(/\r?\n/)) {
        const line = rawLine.trim()
        if (!line || line.startsWith('#')) {
            continue
        }
        const withoutExport = line.startsWith('export ')
            ? line.slice('export '.length).trim()
            : line
        const eq = withoutExport.indexOf('=')
        if (eq <= 0) {
            continue
        }
        const key = withoutExport.slice(0, eq).trim()
        if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(key)) {
            continue
        }
        let value = withoutExport.slice(eq + 1).trim()
        const quote = value[0]
        if ((quote === '"' || quote === "'") && value.endsWith(quote) && value.length >= 2) {
            value = value.slice(1, -1)
        }
        // Single quotes are literal in the shell; double quotes expand. Keep
        // that distinction so `'$HOME'` stays literal like `source` would.
        if (quote !== "'") {
            value = expand(value)
        }
        env[key] = value
    }
    return env
}

/** The runner-only override file. Missing or unreadable → no overrides. */
export function readRunnerEnvLocal(
    homeDir: string = homedir(),
    baseEnv: NodeJS.ProcessEnv = process.env
): Record<string, string> {
    const file = join(homeDir, '.hapi', 'runner.env.local')
    if (!existsSync(file)) {
        return {}
    }
    try {
        return parseEnvFile(readFileSync(file, 'utf8'), baseEnv)
    } catch {
        return {}
    }
}

/**
 * Environment for the spawned `runner start-sync` process: the current process
 * env with `runner.env.local` laid on top. The overrides always win, matching
 * the launchd launcher (which sources this file after the login env).
 */
export function runnerChildEnv(
    base: NodeJS.ProcessEnv = process.env,
    homeDir: string = homedir()
): NodeJS.ProcessEnv {
    return { ...base, ...readRunnerEnvLocal(homeDir, base) }
}
