DROP VIEW IF EXISTS vw_cronograma_partidas CASCADE;
DROP VIEW IF EXISTS vw_painel_principal CASCADE;
DROP FUNCTION IF EXISTS fn_buscar_jogadores(VARCHAR) CASCADE;
DROP FUNCTION IF EXISTS fn_registrar_log_partida() CASCADE;
DROP FUNCTION IF EXISTS fn_validar_e_preparar_partida() CASCADE;
DROP TABLE IF EXISTS historico_partidas CASCADE;
DROP TABLE IF EXISTS partidas CASCADE;
DROP TABLE IF EXISTS categorias CASCADE;
DROP TABLE IF EXISTS jogadores CASCADE;

CREATE TABLE jogadores (
    id_jogador SERIAL PRIMARY KEY,
    nickname VARCHAR(50) NOT NULL UNIQUE,
    email VARCHAR(120) NOT NULL UNIQUE,
    status VARCHAR(20) NOT NULL DEFAULT 'ATIVO',
    data_cadastro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_jogador_status CHECK (status IN ('ATIVO', 'INATIVO', 'BANIDO'))
);

CREATE TABLE categorias (
    id_categoria SERIAL PRIMARY KEY,
    nome VARCHAR(60) NOT NULL UNIQUE,
    descricao TEXT NOT NULL
);

CREATE TABLE partidas (
    id_partida SERIAL PRIMARY KEY,
    titulo VARCHAR(120) NOT NULL,
    data_partida TIMESTAMP NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'AGENDADA',
    criado_em TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_jogador INT NOT NULL,
    id_categoria INT NOT NULL,
    CONSTRAINT fk_partida_jogador FOREIGN KEY (id_jogador)
        REFERENCES jogadores (id_jogador) ON DELETE RESTRICT,
    CONSTRAINT fk_partida_categoria FOREIGN KEY (id_categoria)
        REFERENCES categorias (id_categoria) ON DELETE RESTRICT,
    CONSTRAINT chk_partida_status CHECK (status IN ('AGENDADA', 'EM_ANDAMENTO', 'FINALIZADA', 'CANCELADA'))
);

CREATE TABLE historico_partidas (
    id_historico SERIAL PRIMARY KEY,
    id_partida INT NOT NULL,
    acao VARCHAR(50) NOT NULL,
    detalhes TEXT NOT NULL,
    data_registro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_historico_partida FOREIGN KEY (id_partida)
        REFERENCES partidas (id_partida) ON DELETE CASCADE
);

CREATE OR REPLACE FUNCTION fn_validar_e_preparar_partida()
RETURNS TRIGGER AS $$
DECLARE
    v_status_jogador VARCHAR(20);
    v_nickname VARCHAR(50);
BEGIN
    SELECT status, nickname
      INTO v_status_jogador, v_nickname
      FROM jogadores
     WHERE id_jogador = NEW.id_jogador;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Erro de integridade: Jogador ID % não encontrado.', NEW.id_jogador;
    END IF;

    IF v_status_jogador <> 'ATIVO' THEN
        RAISE EXCEPTION 'Operação bloqueada: O jogador "%" está com status "%" e não pode agendar partidas.',
            v_nickname, v_status_jogador;
    END IF;

    NEW.criado_em := CURRENT_TIMESTAMP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validar_partida
BEFORE INSERT ON partidas
FOR EACH ROW
EXECUTE FUNCTION fn_validar_e_preparar_partida();

CREATE OR REPLACE FUNCTION fn_registrar_log_partida()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO historico_partidas (id_partida, acao, detalhes, data_registro)
    VALUES (
        NEW.id_partida,
        'CRIACAO_PARTIDA',
        FORMAT('Partida "%s" criada para o jogador ID %s com status %s.', NEW.titulo, NEW.id_jogador, NEW.status),
        CURRENT_TIMESTAMP
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_criacao_partida
AFTER INSERT ON partidas
FOR EACH ROW
EXECUTE FUNCTION fn_registrar_log_partida();

INSERT INTO jogadores (nickname, email, status) VALUES
('ShadowStriker', 'shadow.striker@arena.gg', 'ATIVO'),
('ValkyrieBR', 'valkyrie.br@arena.gg', 'ATIVO'),
('CyberNinja', 'cyber.ninja@arena.gg', 'ATIVO'),
('ToxicPlayer99', 'toxic99@arena.gg', 'BANIDO');

INSERT INTO categorias (nome, descricao) VALUES
('FPS Tático', 'Jogos de tiro em primeira pessoa com foco em estratégia e objetivos em equipe.'),
('MOBA', 'Arena de batalha multijogador online com destruição de estruturas e controle de mapa.'),
('Battle Royale', 'Sobrevivência em arena com redução progressiva de área até o último jogador/esquadrão.');

INSERT INTO partidas (titulo, data_partida, status, id_jogador, id_categoria) VALUES
('Final Regional - Liga Alpha', CURRENT_TIMESTAMP + INTERVAL '2 days', 'AGENDADA', 1, 1),
('Qualificatória Aberta - Copa Sul', CURRENT_TIMESTAMP + INTERVAL '5 days', 'AGENDADA', 2, 2),
('Desafio Relâmpago Solo', CURRENT_TIMESTAMP + INTERVAL '10 days', 'AGENDADA', 3, 3);

CREATE OR REPLACE VIEW vw_painel_principal AS
SELECT
    j.nickname AS nickname_jogador,
    p.titulo AS titulo_partida,
    c.nome AS modalidade_jogo,
    p.data_partida,
    p.status AS status_disputa
FROM partidas p
INNER JOIN jogadores j ON p.id_jogador = j.id_jogador
INNER JOIN categorias c ON p.id_categoria = c.id_categoria;

CREATE OR REPLACE VIEW vw_cronograma_partidas AS
SELECT
    p.id_partida,
    p.titulo AS titulo_partida,
    p.data_partida,
    p.status AS status_partida,
    GREATEST(0, EXTRACT(DAY FROM (p.data_partida - CURRENT_TIMESTAMP))::INT) AS dias_restantes,
    j.nickname AS nickname_responsavel
FROM partidas p
INNER JOIN jogadores j ON p.id_jogador = j.id_jogador
ORDER BY p.data_partida ASC;

CREATE OR REPLACE FUNCTION fn_buscar_jogadores(p_termo VARCHAR)
RETURNS TABLE (
    id_jogador INT,
    nickname VARCHAR,
    email VARCHAR,
    status VARCHAR,
    data_cadastro TIMESTAMP
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        j.id_jogador,
        j.nickname,
        j.email,
        j.status,
        j.data_cadastro
    FROM jogadores j
    WHERE j.nickname ILIKE '%' || p_termo || '%'
       OR j.email ILIKE '%' || p_termo || '%'
    ORDER BY j.nickname ASC;
END;
$$ LANGUAGE plpgsql;