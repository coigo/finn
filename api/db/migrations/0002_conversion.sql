-- +goose NO TRANSACTION
-- +goose Up
-- Converte todas as colunas monetárias de decimal em reais (ex.: TEXT "1497.05")
-- para INTEGER em centavos (ex.: 149705), reconstruindo as tabelas no schema STRICT.
--
-- Colunas convertidas:
--   movimentacoes.valor, movimentacoes_parcelas.valor, movimentacoes_persistentes.valor,
--   saldos.valor, saldos_historico.valor, salarios.valor,
--   aportes.precoMedio, aportes_historico.preco
--
-- Segurança:
--   * Se a coluna já for INTEGER (banco novo / já migrado), o valor é copiado como está.
--     Só é multiplicado por 100 quando a coluna de origem NÃO é INTEGER.
--   * SQLite não altera tipo de coluna, então cada tabela é recriada
--     (create *_new -> copia -> drop -> rename), seguindo o procedimento oficial.
--   * foreign_keys precisa ficar OFF durante o rebuild (senão o DROP TABLE dispara
--     ON DELETE CASCADE / SET NULL nas tabelas filhas). Por isso esta migration roda
--     fora da transação do goose e controla BEGIN/COMMIT sozinha.
--     IMPORTANTE: use db.SetMaxOpenConns(1) no sql.DB do goose, para que PRAGMA,
--     BEGIN e COMMIT rodem na mesma conexão.

PRAGMA foreign_keys = OFF;

BEGIN;

-- limpa sobras de uma execução anterior que tenha falhado
DROP TABLE IF EXISTS movimentacoes_new;
DROP TABLE IF EXISTS movimentacoes_parcelas_new;
DROP TABLE IF EXISTS movimentacoes_persistentes_new;
DROP TABLE IF EXISTS saldos_new;
DROP TABLE IF EXISTS saldos_historico_new;
DROP TABLE IF EXISTS aportes_new;
DROP TABLE IF EXISTS aportes_historico_new;
DROP TABLE IF EXISTS salarios_new;

-- ---------------------------------------------------------------- movimentacoes_parcelas
CREATE TABLE movimentacoes_parcelas_new (
    id          INTEGER PRIMARY KEY,
    valor       INTEGER NOT NULL,
    numero      INTEGER NOT NULL,
    tipo        INTEGER NOT NULL CHECK (tipo IN (0, 1, 2)),
    categoriaId INTEGER NOT NULL REFERENCES movimentacoes_categorias(id) ON DELETE RESTRICT,
    descricao   TEXT    NOT NULL,
    vencimento  TEXT    NOT NULL,
    criadoEm    TEXT    NOT NULL,
    paga        INTEGER NOT NULL DEFAULT 0 CHECK (paga IN (0, 1))
) STRICT;

INSERT INTO movimentacoes_parcelas_new (id, valor, numero, tipo, categoriaId, descricao, vencimento, criadoEm, paga)
SELECT id,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('movimentacoes_parcelas') WHERE name = 'valor') = 'INTEGER'
            THEN valor
            ELSE CAST(ROUND(CAST(valor AS REAL) * 100) AS INTEGER) END,
       numero, tipo, categoriaId, descricao, vencimento, criadoEm, paga
FROM movimentacoes_parcelas;

-- ---------------------------------------------------------------- movimentacoes_persistentes
CREATE TABLE movimentacoes_persistentes_new (
    id          INTEGER PRIMARY KEY,
    valor       INTEGER NOT NULL,
    descricao   TEXT    NOT NULL,
    tipo        INTEGER NOT NULL CHECK (tipo IN (0, 1, 2)),
    categoriaId INTEGER NOT NULL REFERENCES movimentacoes_categorias(id) ON DELETE RESTRICT,
    criadoEm    TEXT    NOT NULL,
    deletadoEm  TEXT
) STRICT;

INSERT INTO movimentacoes_persistentes_new (id, valor, descricao, tipo, categoriaId, criadoEm, deletadoEm)
SELECT id,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('movimentacoes_persistentes') WHERE name = 'valor') = 'INTEGER'
            THEN valor
            ELSE CAST(ROUND(CAST(valor AS REAL) * 100) AS INTEGER) END,
       descricao, tipo, categoriaId, criadoEm, deletadoEm
FROM movimentacoes_persistentes;

-- ---------------------------------------------------------------- movimentacoes
CREATE TABLE movimentacoes_new (
    id            INTEGER PRIMARY KEY,
    valor         INTEGER NOT NULL,
    tipo          TEXT    NOT NULL CHECK (tipo IN ('ENTRADA', 'SAIDA', 'INVESTIMENTOS')),
    categoriaId   INTEGER NOT NULL REFERENCES movimentacoes_categorias(id) ON DELETE CASCADE,
    descricao     TEXT    NOT NULL,
    data          TEXT    NOT NULL,
    parcelaId     INTEGER REFERENCES movimentacoes_parcelas(id) ON DELETE SET NULL,
    persistenteId INTEGER REFERENCES movimentacoes_persistentes(id) ON DELETE SET NULL,
    criadoEm      TEXT    NOT NULL
) STRICT;

INSERT INTO movimentacoes_new (id, valor, tipo, categoriaId, descricao, data, parcelaId, persistenteId, criadoEm)
SELECT id,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('movimentacoes') WHERE name = 'valor') = 'INTEGER'
            THEN valor
            ELSE CAST(ROUND(CAST(valor AS REAL) * 100) AS INTEGER) END,
       tipo, categoriaId, descricao, data, parcelaId, persistenteId, criadoEm
FROM movimentacoes;

-- ---------------------------------------------------------------- saldos
CREATE TABLE saldos_new (
    id    INTEGER PRIMARY KEY,
    valor INTEGER NOT NULL,
    nome  TEXT NOT NULL
) STRICT;

INSERT INTO saldos_new (id, valor, nome)
SELECT id,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('saldos') WHERE name = 'valor') = 'INTEGER'
            THEN valor
            ELSE CAST(ROUND(CAST(valor AS REAL) * 100) AS INTEGER) END,
       nome
FROM saldos;

-- ---------------------------------------------------------------- saldos_historico
CREATE TABLE saldos_historico_new (
    id       INTEGER PRIMARY KEY,
    valor    INTEGER NOT NULL,
    criadoEm TEXT    NOT NULL,
    resumoId INTEGER NOT NULL REFERENCES saldos(id) ON DELETE CASCADE
) STRICT;

INSERT INTO saldos_historico_new (id, valor, criadoEm, resumoId)
SELECT id,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('saldos_historico') WHERE name = 'valor') = 'INTEGER'
            THEN valor
            ELSE CAST(ROUND(CAST(valor AS REAL) * 100) AS INTEGER) END,
       criadoEm, resumoId
FROM saldos_historico;

-- ---------------------------------------------------------------- aportes
CREATE TABLE aportes_new (
    id            INTEGER PRIMARY KEY,
    identificador TEXT    NOT NULL UNIQUE,
    precoMedio    INTEGER NOT NULL,
    quantidade    INTEGER NOT NULL,
    categoria     TEXT    NOT NULL,
    criadoEm      TEXT    NOT NULL
) STRICT;

INSERT INTO aportes_new (id, identificador, precoMedio, quantidade, categoria, criadoEm)
SELECT id, identificador,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('aportes') WHERE name = 'precoMedio') = 'INTEGER'
            THEN precoMedio
            ELSE CAST(ROUND(CAST(precoMedio AS REAL) * 100) AS INTEGER) END,
       quantidade, categoria, criadoEm
FROM aportes;

-- ---------------------------------------------------------------- aportes_historico
CREATE TABLE aportes_historico_new (
    id            INTEGER PRIMARY KEY,
    preco         INTEGER,
    identificador TEXT    NOT NULL,
    quantidade    INTEGER NOT NULL,
    categoria     TEXT    NOT NULL,
    tipo          TEXT    NOT NULL,
    data          TEXT    NOT NULL,
    criadoEm      TEXT    NOT NULL
) STRICT;

-- preco é nullable: NULL continua NULL
INSERT INTO aportes_historico_new (id, preco, identificador, quantidade, categoria, tipo, data, criadoEm)
SELECT id,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('aportes_historico') WHERE name = 'preco') = 'INTEGER'
            THEN preco
            ELSE CAST(ROUND(CAST(preco AS REAL) * 100) AS INTEGER) END,
       identificador, quantidade, categoria, tipo, data, criadoEm
FROM aportes_historico;

-- ---------------------------------------------------------------- salarios
CREATE TABLE salarios_new (
    id       INTEGER PRIMARY KEY,
    valor    INTEGER NOT NULL,
    criadoEm TEXT    NOT NULL
) STRICT;

INSERT INTO salarios_new (id, valor, criadoEm)
SELECT id,
       CASE WHEN (SELECT UPPER(type) FROM pragma_table_info('salarios') WHERE name = 'valor') = 'INTEGER'
            THEN valor
            ELSE CAST(ROUND(CAST(valor AS REAL) * 100) AS INTEGER) END,
       criadoEm
FROM salarios;

-- ---------------------------------------------------------------- troca das tabelas
DROP TABLE movimentacoes;
DROP TABLE movimentacoes_parcelas;
DROP TABLE movimentacoes_persistentes;
DROP TABLE saldos_historico;
DROP TABLE saldos;
DROP TABLE aportes_historico;
DROP TABLE aportes;
DROP TABLE salarios;

ALTER TABLE movimentacoes_parcelas_new     RENAME TO movimentacoes_parcelas;
ALTER TABLE movimentacoes_persistentes_new RENAME TO movimentacoes_persistentes;
ALTER TABLE movimentacoes_new              RENAME TO movimentacoes;
ALTER TABLE saldos_new                     RENAME TO saldos;
ALTER TABLE saldos_historico_new           RENAME TO saldos_historico;
ALTER TABLE aportes_new                    RENAME TO aportes;
ALTER TABLE aportes_historico_new          RENAME TO aportes_historico;
ALTER TABLE salarios_new                   RENAME TO salarios;

-- ---------------------------------------------------------------- índices (recriados)
CREATE INDEX IF NOT EXISTS idx_movimentacoes_categoriaId ON movimentacoes (categoriaId);
CREATE INDEX IF NOT EXISTS idx_movimentacoes_parcelaId ON movimentacoes (parcelaId);
CREATE INDEX IF NOT EXISTS idx_movimentacoes_persistenteId ON movimentacoes (persistenteId);
CREATE INDEX IF NOT EXISTS idx_movimentacoes_data ON movimentacoes (data);
CREATE INDEX IF NOT EXISTS idx_movimentacoes_parcelas_vencimento ON movimentacoes_parcelas (vencimento);
CREATE INDEX IF NOT EXISTS idx_saldos_historico_resumoId ON saldos_historico (resumoId);
CREATE INDEX IF NOT EXISTS idx_aportes_historico_identificador ON aportes_historico (identificador);

COMMIT;

PRAGMA foreign_keys = ON;

-- +goose Down
-- Irreversível: os valores originais em reais (decimal) não são recriados.
-- Restaure um backup do banco se precisar voltar.
SELECT 1;