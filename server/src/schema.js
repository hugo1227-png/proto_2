
import { readFile } from 'node:fs/promises';

// Contrato derivado das instruções CREATE do projeto.
function splitDefinitions(s) {
  let depth = 0, quote = false, start = 0;
  const out = [];

  for (let i = 0; i < s.length; i++) {
    const c = s[i];

    if (c === "'" && s[i - 1] !== '\\') quote = !quote;
    if (quote) continue;
    if (c === '(') depth++;
    if (c === ')') depth--;

    if (c === ',' && depth === 0) {
      out.push(s.slice(start, i).trim());
      start = i + 1;
    }
  }

  out.push(s.slice(start).trim());
  return out;
}

const cols = s => s.split(',').map(x => x.trim());

const normalizeType = s => s.toLowerCase()
  .replace(/^boolean$/, 'tinyint(1)')
  .replace(
    /^(int|bigint|tinyint)\(\d+\)(?=\s+unsigned$|$)/,
    (m, t) => t === 'tinyint' && m === 'tinyint(1)' ? m : t
  );

export function schemaContract(sql) {
  const tables = {};

  for (const [, name, body] of sql.matchAll(
    /CREATE TABLE IF NOT EXISTS (\w+)\s*\(([\s\S]*?)\) ENGINE=InnoDB/gi
  )) {
    const t = tables[name] = {
      columns: {},
      indexes: [],
      foreign: [],
      checks: []
    };

    for (let line of splitDefinitions(body)) {
      const named = line.match(/^CONSTRAINT (\w+)\s+/i);

      if (named) line = line.slice(named[0].length);

      let m;

      if ((m = line.match(
        /^FOREIGN KEY\s*\(([^)]+)\) REFERENCES (\w+)\s*\(([^)]+)\) ON DELETE (\w+)/i
      ))) {
        t.foreign.push({
          columns: cols(m[1]),
          table: m[2],
          references: cols(m[3]),
          deleteRule: m[4].toUpperCase()
        });
        continue;
      }

      if ((m = line.match(/^CHECK\s*\((.*)\)$/i))) {
        t.checks.push(m[1]);
        continue;
      }

      if ((m = line.match(
        /^(PRIMARY KEY|UNIQUE KEY|INDEX)\s*(?:\w+\s*)?\(([^)]+)\)/i
      ))) {
        t.indexes.push({
          kind: m[1].toUpperCase(),
          columns: cols(m[2])
        });
        continue;
      }

      m = line.match(
        /^(\w+)\s+([A-Z]+(?:\([^)]*\))?(?: UNSIGNED)?)(.*)$/is
      );

      if (!m) {
        throw Error(`Contrato SQL: ${name}: ${line}`);
      }

      const [, column, type, rest] = m;
      const primary = /\bPRIMARY KEY\b/i.test(rest);

      t.columns[column] = {
        type: normalizeType(type),
        nullable: !primary && !/\bNOT NULL\b/i.test(rest),
        auto: /\bAUTO_INCREMENT\b/i.test(rest)
      };

      if (primary || /\bUNIQUE\b/i.test(rest)) {
        t.indexes.push({
          kind: primary ? 'PRIMARY KEY' : 'UNIQUE KEY',
          columns: [column]
        });
      }
    }
  }

  for (const [table, columns] of [
    ['social_notifications', ['recipient_id', 'kind', 'actor_id']],
    ['social_notifications', ['push_after', 'push_attempts', 'created_at']],
    ['reviews', ['user_id', 'updated_at', 'place_id']],
    ['community_places', ['author_id', 'created_at', 'place_id']],
    ['experiences', ['user_id', 'pinned_at', 'created_at', 'id']],
    ['users', ['searchable', 'name', 'id']]
  ]) {
    tables[table].indexes.push({
      kind: 'INDEX',
      columns
    });
  }

  return tables;
}

export async function loadSchemaContract() {
  return schemaContract(
    await readFile(
      new URL('../sql/create.sql', import.meta.url),
      'utf8'
    )
  );
}

const groupBy = (rows, key) => rows.reduce((out, r) => {
  (out[key(r)] ??= []).push(r);
  return out;
}, Object.create(null));

const equal = (a, b) =>
  JSON.stringify(a) === JSON.stringify(b);

const normCheck = s => String(s)
  .toLowerCase()
  .replace(/\blcase\s*\(/g, 'lower(')
  .replace(/[`()\s]/g, '')
  .replace(/!=/g, '<>')
  .replace(/_utf8mb[34](?=')/g, '');

export function schemaProblems(contract, metadata) {
  const problems = [];

  for (const [table, expected] of Object.entries(contract)) {
    const info = metadata.tables.find(
      r => r.table_name === table
    );

    if (!info) {
      problems.push(`${table}: tabela em falta`);
      continue;
    }

    if (info.engine !== 'InnoDB') {
      problems.push(`${table}: motor InnoDB necessário`);
    }

    // Validar colunas.
    for (const [name, col] of Object.entries(expected.columns)) {
      const actual = metadata.columns.find(
        r => r.table_name === table &&
             r.column_name === name
      );

      if (!actual) {
        problems.push(`${table}.${name}: coluna em falta`);
        continue;
      }

      const actualType = normalizeType(actual.column_type);

      // MariaDB representa JSON como LONGTEXT.
      const jsonAlias =
        metadata.maria &&
        col.type === 'json' &&
        actualType === 'longtext' &&
        actual.collation_name === 'utf8mb4_bin' &&
        metadata.checks.some(
          r => r.table_name === table &&
               r.enforced === 'YES' &&
               normCheck(r.check_clause) ===
                 normCheck(`json_valid(${name})`)
        );

      if (
        (actualType !== col.type && !jsonAlias) ||
        (actual.is_nullable === 'YES') !== col.nullable ||
        col.auto && !actual.extra.includes('auto_increment')
      ) {
        problems.push(
          `${table}.${name}: tipo/nulabilidade incompatível ` +
          `(esperado ${col.type}${col.nullable ? ' NULL' : ' NOT NULL'})`
        );
      }
    }

    // Validar índices.
    const indexes = Object.values(
      groupBy(
        metadata.indexes.filter(
          r => r.table_name === table
        ),
        r => r.index_name
      )
    );

    for (const idx of expected.indexes) {
      const valid = indexes.some(rows => {
        const ordered = [...rows].sort(
          (a, b) => a.seq_in_index - b.seq_in_index
        );

        const names = ordered.map(r => r.column_name);

        if (ordered.some(
          r => r.sub_part != null || r.is_visible === 'NO'
        )) {
          return false;
        }

        if (idx.kind === 'PRIMARY KEY') {
          return ordered[0].index_name === 'PRIMARY' &&
                 equal(names, idx.columns);
        }

        if (idx.kind === 'UNIQUE KEY') {
          return Number(ordered[0].non_unique) === 0 &&
                 equal(names, idx.columns);
        }

        return equal(
          names.slice(0, idx.columns.length),
          idx.columns
        );
      });

      if (!valid) {
        problems.push(
          `${table}: ${idx.kind} (${idx.columns.join(', ')}) em falta`
        );
      }
    }

    // Validar chaves estrangeiras.
    const fks = Object.values(
      groupBy(
        metadata.foreign.filter(
          r => r.table_name === table
        ),
        r => r.constraint_name
      )
    );

    for (const fk of expected.foreign) {
      const valid = fks.some(rows => {
        const ordered = [...rows].sort(
          (a, b) => a.ordinal_position - b.ordinal_position
        );

        return (
          equal(
            ordered.map(r => r.column_name),
            fk.columns
          ) &&
          equal(
            ordered.map(r => r.referenced_column_name),
            fk.references
          ) &&
          ordered[0].referenced_table_name === fk.table &&
          ordered[0].delete_rule === fk.deleteRule &&
          ordered[0].referenced_table_schema ===
            ordered[0].table_schema
        );
      });

      if (!valid) {
        problems.push(
          `${table}: FK (${fk.columns.join(', ')}) ` +
          `-> ${fk.table} ON DELETE ${fk.deleteRule} em falta`
        );
      }
    }

    // Validar restrições CHECK.
    for (const check of expected.checks) {
      if (!metadata.checks.some(
        r => r.table_name === table &&
             r.enforced === 'YES' &&
             normCheck(r.check_clause) === normCheck(check)
      )) {
        problems.push(
          `${table}: CHECK (${check}) em falta ou incompatível`
        );
      }
    }
  }

  // Validar unicidade dos usernames.
  const usernameRows = metadata.indexes.filter(
    r => r.table_name === 'users' &&
         r.index_name === 'uq_users_username_nonempty'
  );

  const generated = metadata.columns.find(
    r => r.table_name === 'users' &&
         r.column_name === 'username_normalized'
  );

  const username =
    usernameRows.length === 1 &&
    usernameRows.every(r =>
      Number(r.non_unique) === 0 &&
      r.is_visible !== 'NO' &&
      r.sub_part == null &&
      (
        metadata.maria
          ? r.column_name === 'username_normalized' &&
            generated &&
            /generated/i.test(generated.extra) &&
            generated.is_nullable === 'YES' &&
            normalizeType(generated.column_type) === 'varchar(80)' &&
            normCheck(generated.generation_expression) ===
              "nulliflowertrimusername,''"
          : normCheck(r.expression) ===
              "nulliflowertrimusername,''"
      )
    );

  if (!username) {
    problems.push(
      'users: índice único funcional de username em falta ou incompatível'
    );
  }

  return problems;
}

export async function validateSchema(db) {

  // Detetar automaticamente MariaDB ou MySQL.
  const [[server]] = await db.query(
    'SELECT VERSION() AS version'
  );

  const version = String(server?.version ?? '');
  const maria = /mariadb/i.test(version);

  const v = (
    maria ? version.replace(/^5\.5\.5-/, '') : version
  ).match(/^(\d+)\.(\d+)\.(\d+)/)?.slice(1).map(Number);

  const supported = v && (
    maria
      ? (
          v[0] > 10 ||
          v[0] === 10 && v[1] >= 4
        )
      : (
          v[0] > 8 ||
          v[0] === 8 && (v[1] > 0 || v[2] >= 16)
        )
  );

  if (!supported) {
    const e = new Error(
      `Servidor ${version || 'desconhecido'} não suportado. ` +
      'Usa MariaDB 10.4+ (teste local) ou MySQL 8.0.16+.'
    );

    e.code = 'GUNDUA_SCHEMA';
    throw e;
  }

  if (maria) {
    const [[flags]] = await db.query(`
      SELECT
        @@SESSION.check_constraint_checks AS checks_enabled,
        @@SESSION.foreign_key_checks AS foreign_enabled
    `);

    if (
      Number(flags?.checks_enabled) !== 1 ||
      Number(flags?.foreign_enabled) !== 1
    ) {
      const e = new Error(
        'MariaDB: ativa check_constraint_checks e ' +
        'foreign_key_checks antes de iniciar.'
      );

      e.code = 'GUNDUA_SCHEMA';
      throw e;
    }
  }

  const contract = await loadSchemaContract();

  const queries = {

    tables: `
      SELECT
        TABLE_NAME AS table_name,
        ENGINE AS engine
      FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_TYPE = 'BASE TABLE'
    `,

    columns: `
      SELECT
        TABLE_NAME AS table_name,
        COLUMN_NAME AS column_name,
        COLUMN_TYPE AS column_type,
        IS_NULLABLE AS is_nullable,
        EXTRA AS extra,
        COLLATION_NAME AS collation_name,
        GENERATION_EXPRESSION AS generation_expression
      FROM information_schema.COLUMNS
      WHERE TABLE_SCHEMA = DATABASE()
    `,

    // Compatibilidade com MariaDB.
    // MariaDB utiliza IGNORED em vez de IS_VISIBLE.
    indexes: `
      SELECT
        TABLE_NAME AS table_name,
        INDEX_NAME AS index_name,
        NON_UNIQUE AS non_unique,
        SEQ_IN_INDEX AS seq_in_index,
        COLUMN_NAME AS column_name,
        SUB_PART AS sub_part,
        ${
          maria
            ? (v[0] === 10 && v[1] < 6
        ? "'YES' AS is_visible, NULL AS expression"
        : "CASE WHEN IGNORED='YES' THEN 'NO' ELSE 'YES' END AS is_visible, NULL AS expression")
            : 'IS_VISIBLE AS is_visible, EXPRESSION AS expression'
        }
      FROM information_schema.STATISTICS
      WHERE TABLE_SCHEMA = DATABASE()
    `,

    foreign: `
      SELECT
        k.TABLE_NAME AS table_name,
        k.CONSTRAINT_NAME AS constraint_name,
        k.COLUMN_NAME AS column_name,
        k.ORDINAL_POSITION AS ordinal_position,
        k.REFERENCED_TABLE_NAME AS referenced_table_name,
        k.REFERENCED_COLUMN_NAME AS referenced_column_name,
        k.REFERENCED_TABLE_SCHEMA AS referenced_table_schema,
        k.TABLE_SCHEMA AS table_schema,
        r.DELETE_RULE AS delete_rule
      FROM information_schema.KEY_COLUMN_USAGE k
      JOIN information_schema.REFERENTIAL_CONSTRAINTS r
        ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA
        AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME
        AND r.TABLE_NAME = k.TABLE_NAME
      WHERE k.TABLE_SCHEMA = DATABASE()
        AND k.REFERENCED_TABLE_NAME IS NOT NULL
    `,

    checks: maria
      ? `
        SELECT
          TABLE_NAME AS table_name,
          'YES' AS enforced,
          CHECK_CLAUSE AS check_clause
        FROM information_schema.CHECK_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
      `
      : `
        SELECT
          t.TABLE_NAME AS table_name,
          t.ENFORCED AS enforced,
          c.CHECK_CLAUSE AS check_clause
        FROM information_schema.TABLE_CONSTRAINTS t
        JOIN information_schema.CHECK_CONSTRAINTS c
          ON c.CONSTRAINT_SCHEMA = t.CONSTRAINT_SCHEMA
          AND c.CONSTRAINT_NAME = t.CONSTRAINT_NAME
        WHERE t.TABLE_SCHEMA = DATABASE()
          AND t.CONSTRAINT_TYPE = 'CHECK'
      `
  };

  const metadata = { maria };

  for (const [key, sql] of Object.entries(queries)) {
    [metadata[key]] = await db.query(sql);
  }

  const issues = schemaProblems(contract, metadata);

  if (!issues.length) {
    const [rows] = await db.query(`
      SELECT user_id
      FROM travel_preferences
      WHERE index_ready = 0
      LIMIT 1
    `);

    if (rows.length) {
      issues.push(
        'travel_preferences: perfis sem índice ' +
        '(npm run migrate:performance)'
      );
    }
  }

  if (issues.length) {
    const e = new Error(
      'Esquema MySQL incompatível:\n- ' +
      issues.join('\n- ') +
      '\nConsulta FIABILIDADE.md e executa as ' +
      'migrações em falta com a API parada.'
    );

    e.code = 'GUNDUA_SCHEMA';
    throw e;
  }

  return {
    tables: Object.keys(contract).length
  };
}
