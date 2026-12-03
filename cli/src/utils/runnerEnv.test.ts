import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { parseEnvFile, readRunnerEnvLocal, runnerChildEnv } from './runnerEnv'

describe('parseEnvFile', () => {
    it('reads export lines, bare assignments, quotes and comments', () => {
        expect(parseEnvFile([
            '# comment',
            '',
            'export ANTHROPIC_BASE_URL="https://gateway.test"',
            "export ANTHROPIC_MODEL='deepseek-flash-1017'",
            'PLAIN=value',
            'export EMPTY=',
            'export SPACED = "x"',
            'not a valid line',
            'export 9BAD=value',
        ].join('\n'))).toEqual({
            ANTHROPIC_BASE_URL: 'https://gateway.test',
            ANTHROPIC_MODEL: 'deepseek-flash-1017',
            PLAIN: 'value',
            EMPTY: '',
            SPACED: 'x',
        })
    })

    it('keeps an empty override empty — that is how AUTH_TOKEN is cleared', () => {
        expect(parseEnvFile('export ANTHROPIC_AUTH_TOKEN=""')).toEqual({ ANTHROPIC_AUTH_TOKEN: '' })
    })

    it('does not evaluate shell syntax', () => {
        expect(parseEnvFile('export A=$(whoami)')).toEqual({ A: '$(whoami)' })
    })

    it('expands $VAR and ${VAR} from the base env and earlier lines', () => {
        expect(parseEnvFile([
            'export BASE_DIR="/opt/data"',
            'export TOKEN_FILE="$HOME/.hapi/token"',
            'export BRACED="${BASE_DIR}/x"',
            // Single quotes are literal, as in the shell.
            "export LITERAL='$HOME/x'",
            'export UNKNOWN="$NOPE/x"',
        ].join('\n'), { HOME: '/Users/test' })).toEqual({
            BASE_DIR: '/opt/data',
            TOKEN_FILE: '/Users/test/.hapi/token',
            BRACED: '/opt/data/x',
            LITERAL: '$HOME/x',
            UNKNOWN: '/x',
        })
    })
})

describe('runnerChildEnv', () => {
    function homeWithEnvLocal(contents: string): string {
        const home = mkdtempSync(join(tmpdir(), 'hapi-runner-env-'))
        mkdirSync(join(home, '.hapi'), { recursive: true })
        writeFileSync(join(home, '.hapi', 'runner.env.local'), contents)
        return home
    }

    it('lays the override file on top of the login env', () => {
        const home = homeWithEnvLocal([
            'export ANTHROPIC_BASE_URL="https://gateway.test"',
            'export ANTHROPIC_MODEL="deepseek-flash-1017"',
            'export ANTHROPIC_AUTH_TOKEN=""',
        ].join('\n'))

        expect(runnerChildEnv({
            ANTHROPIC_BASE_URL: 'https://api.deepseek.com/anthropic',
            ANTHROPIC_MODEL: 'deepseek-v4-flash[1m]',
            ANTHROPIC_AUTH_TOKEN: 'sk-official',
            PATH: '/usr/bin',
        }, home)).toEqual({
            ANTHROPIC_BASE_URL: 'https://gateway.test',
            ANTHROPIC_MODEL: 'deepseek-flash-1017',
            // Empty override clears the official token so the API key is used.
            ANTHROPIC_AUTH_TOKEN: '',
            PATH: '/usr/bin',
        })
    })

    it('leaves the env untouched when the file is absent', () => {
        const home = mkdtempSync(join(tmpdir(), 'hapi-runner-env-'))
        const base = { ANTHROPIC_BASE_URL: 'https://api.deepseek.com/anthropic' }
        expect(runnerChildEnv(base, home)).toEqual(base)
        expect(readRunnerEnvLocal(home)).toEqual({})
    })
})
