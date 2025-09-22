-- Stored Procedures e Functions para o Sistema de Livros

-- Function to generate cryptographically secure session tokens
-- Returns JSON with 'selector' and 'token' that should be combined client-side
CREATE OR REPLACE FUNCTION gerar_token_sessao()
RETURNS JSON AS $$
DECLARE
    selector_bytes BYTEA;
    token_bytes BYTEA;
    selector_hex VARCHAR(32);
    token_hex VARCHAR(64);
BEGIN
    -- Generate 16 random bytes for selector (32 hex characters)
    selector_bytes := gen_random_bytes(16);
    selector_hex := encode(selector_bytes, 'hex');
    
    -- Generate 32 random bytes for token (64 hex characters)
    token_bytes := gen_random_bytes(32);
    token_hex := encode(token_bytes, 'hex');
    
    RETURN json_build_object(
        'selector', selector_hex,
        'token', token_hex,
        'combined', selector_hex || ':' || token_hex
    );
END;
$$ LANGUAGE plpgsql;

-- Function to hash session token using SHA-256
CREATE OR REPLACE FUNCTION hash_session_token(token_value TEXT)
RETURNS VARCHAR(64) AS $$
BEGIN
    RETURN encode(digest(convert_to(token_value, 'UTF8'), 'sha256'), 'hex');
END;
$$ LANGUAGE plpgsql;

-- Function to create a new user session with secure token handling
CREATE OR REPLACE FUNCTION criar_sessao_usuario(
    p_usuario_id UUID,
    p_ip_address VARCHAR(45) DEFAULT NULL,
    p_user_agent TEXT DEFAULT NULL,
    p_duracao_horas INTEGER DEFAULT 24
)
RETURNS JSON AS $$
DECLARE
    token_data JSON;
    selector_value VARCHAR(32);
    token_value VARCHAR(64);
    token_hash VARCHAR(64);
    data_exp TIMESTAMP;
    sessao_id UUID;
BEGIN
    -- Generate secure tokens
    SELECT gerar_token_sessao() INTO token_data;
    selector_value := (token_data->>'selector')::VARCHAR(32);
    token_value := (token_data->>'token')::VARCHAR(64);
    
    -- Hash the token for storage
    token_hash := hash_session_token(token_value);
    
    -- Calculate expiration time
    data_exp := CURRENT_TIMESTAMP + INTERVAL '1 hour' * p_duracao_horas;
    
    -- Insert session record
    INSERT INTO sessoes_usuario (
        usuario_id, token_selector, token_hash, ip_address, 
        user_agent, data_expiracao, ativa
    ) VALUES (
        p_usuario_id, selector_value, token_hash, p_ip_address,
        p_user_agent, data_exp, true
    ) RETURNING id INTO sessao_id;
    
    -- Return the session info with unhashed token (only time it's available)
    RETURN json_build_object(
        'sessao_id', sessao_id,
        'token_completo', selector_value || ':' || token_value,
        'data_expiracao', data_exp,
        'success', true
    );
EXCEPTION
    WHEN OTHERS THEN
        RETURN json_build_object('success', false, 'error', SQLERRM);
END;
$$ LANGUAGE plpgsql;

-- Function to validate session token securely
CREATE OR REPLACE FUNCTION validar_sessao_usuario(token_completo TEXT)
RETURNS JSON AS $$
DECLARE
    token_parts TEXT[];
    selector_value VARCHAR(32);
    token_value VARCHAR(64);
    token_hash VARCHAR(64);
    session_record RECORD;
    usuario_info JSON;
BEGIN
    -- Parse the combined token (selector:token)
    token_parts := string_to_array(token_completo, ':');
    
    IF array_length(token_parts, 1) != 2 THEN
        RETURN json_build_object('valid', false, 'error', 'Invalid token format');
    END IF;
    
    selector_value := token_parts[1];
    token_value := token_parts[2];
    
    -- Hash the provided token
    token_hash := hash_session_token(token_value);
    
    -- Find session by selector and validate hash
    SELECT s.*, u.nome as usuario_nome, u.email as usuario_email
    INTO session_record
    FROM sessoes_usuario s
    INNER JOIN usuarios u ON s.usuario_id = u.id
    WHERE s.token_selector = selector_value
      AND s.token_hash = token_hash
      AND s.ativa = true
      AND s.data_expiracao > CURRENT_TIMESTAMP
      AND u.ativo = true;
    
    IF NOT FOUND THEN
        RETURN json_build_object('valid', false, 'error', 'Session not found or expired');
    END IF;
    
    -- Update last login time
    UPDATE usuarios 
    SET data_ultimo_login = CURRENT_TIMESTAMP 
    WHERE id = session_record.usuario_id;
    
    -- Return session validation result
    RETURN json_build_object(
        'valid', true,
        'usuario_id', session_record.usuario_id,
        'usuario_nome', session_record.usuario_nome,
        'usuario_email', session_record.usuario_email,
        'sessao_id', session_record.id,
        'data_expiracao', session_record.data_expiracao
    );
EXCEPTION
    WHEN OTHERS THEN
        RETURN json_build_object('valid', false, 'error', SQLERRM);
END;
$$ LANGUAGE plpgsql;

-- Function to invalidate a session (logout)
CREATE OR REPLACE FUNCTION invalidar_sessao_usuario(token_completo TEXT)
RETURNS BOOLEAN AS $$
DECLARE
    token_parts TEXT[];
    selector_value VARCHAR(32);
    token_value VARCHAR(64);
    p_token_hash VARCHAR(64);
BEGIN
    -- Parse the combined token (selector:token)
    token_parts := string_to_array(token_completo, ':');
    
    IF array_length(token_parts, 1) != 2 THEN
        RETURN false;
    END IF;
    
    selector_value := token_parts[1];
    token_value := token_parts[2];
    p_token_hash := hash_session_token(token_value);
    
    -- Deactivate the session
    UPDATE sessoes_usuario 
    SET ativa = false, updated_at = CURRENT_TIMESTAMP
    WHERE token_selector = selector_value 
      AND token_hash = p_token_hash 
      AND ativa = true;
    
    RETURN FOUND;
EXCEPTION
    WHEN OTHERS THEN
        RETURN false;
END;
$$ LANGUAGE plpgsql;

-- Function para validar e limpar sessões expiradas
CREATE OR REPLACE FUNCTION limpar_sessoes_expiradas()
RETURNS INTEGER AS $$
DECLARE
    sessoes_removidas INTEGER;
BEGIN
    DELETE FROM sessoes_usuario 
    WHERE data_expiracao < CURRENT_TIMESTAMP 
       OR ativa = false;
    
    GET DIAGNOSTICS sessoes_removidas = ROW_COUNT;
    RETURN sessoes_removidas;
END;
$$ LANGUAGE plpgsql;

-- Function para calcular estatísticas de usuário
CREATE OR REPLACE FUNCTION calcular_estatisticas_usuario(p_usuario_id UUID)
RETURNS JSON AS $$
DECLARE
    stats JSON;
BEGIN
    -- Usar subqueries para evitar Cartesian products
    SELECT json_build_object(
        'usuario_id', p_usuario_id,
        'livros_lidos', (
            SELECT COUNT(*) FROM leituras l WHERE l.usuario_id = p_usuario_id AND l.status = 'Lido'
        ),
        'livros_lendo', (
            SELECT COUNT(*) FROM leituras l WHERE l.usuario_id = p_usuario_id AND l.status = 'Lendo'
        ),
        'lista_para_ler', (
            SELECT COUNT(*) FROM leituras l WHERE l.usuario_id = p_usuario_id AND l.status = 'Para ler'
        ),
        'livros_abandonados', (
            SELECT COUNT(*) FROM leituras l WHERE l.usuario_id = p_usuario_id AND l.status = 'Abandonado'
        ),
        'total_avaliacoes', (
            SELECT COUNT(*) FROM avaliacoes av WHERE av.usuario_id = p_usuario_id
        ),
        'media_notas_dadas', COALESCE((
            SELECT ROUND(AVG(av.nota), 2) FROM avaliacoes av WHERE av.usuario_id = p_usuario_id
        ), 0),
        'total_favoritos', (
            SELECT COUNT(*) FROM favoritos f WHERE f.usuario_id = p_usuario_id
        ),
        'paginas_lidas_total', COALESCE((
            SELECT SUM(
                CASE 
                    WHEN l.status = 'Lido' THEN li.numero_paginas 
                    WHEN l.status = 'Lendo' THEN ROUND(li.numero_paginas * l.progresso / 100.0)
                    ELSE 0
                END
            )
            FROM leituras l
            INNER JOIN livros li ON l.livro_id = li.id
            WHERE l.usuario_id = p_usuario_id
        ), 0),
        'livros_lidos_este_ano', (
            SELECT COUNT(*) 
            FROM leituras l 
            WHERE l.usuario_id = p_usuario_id 
              AND l.status = 'Lido'
              AND EXTRACT(YEAR FROM l.data_fim) = EXTRACT(YEAR FROM CURRENT_DATE)
        ),
        'ultima_leitura', (
            SELECT MAX(l.data_fim) FROM leituras l WHERE l.usuario_id = p_usuario_id
        ),
        'genero_favorito', (
            SELECT c.nome 
            FROM leituras lr
            INNER JOIN livros li2 ON lr.livro_id = li2.id
            INNER JOIN categorias c ON li2.categoria_id = c.id
            WHERE lr.usuario_id = p_usuario_id AND lr.status = 'Lido'
            GROUP BY c.nome
            ORDER BY COUNT(*) DESC
            LIMIT 1
        )
    ) INTO stats;
    
    RETURN COALESCE(stats, '{}'::json);
END;
$$ LANGUAGE plpgsql;

-- Function para buscar livros com filtros avançados
CREATE OR REPLACE FUNCTION buscar_livros(
    p_termo TEXT DEFAULT NULL,
    p_categoria_id UUID DEFAULT NULL,
    p_autor_id UUID DEFAULT NULL,
    p_nota_minima INTEGER DEFAULT NULL,
    p_ano_inicio INTEGER DEFAULT NULL,
    p_ano_fim INTEGER DEFAULT NULL,
    p_idioma VARCHAR(50) DEFAULT NULL,
    p_ordenar_por VARCHAR(20) DEFAULT 'titulo',
    p_ordem VARCHAR(4) DEFAULT 'ASC',
    p_limite INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    id UUID,
    titulo VARCHAR(300),
    subtitulo VARCHAR(300),
    categoria_nome VARCHAR(100),
    autores TEXT,
    media_avaliacoes NUMERIC,
    total_avaliacoes BIGINT,
    data_publicacao DATE,
    capa_url VARCHAR(500),
    numero_paginas INTEGER,
    preco DECIMAL(10,2)
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        l.id,
        l.titulo,
        l.subtitulo,
        c.nome as categoria_nome,
        -- Usar subquery para autores para evitar Cartesian product
        (
            SELECT STRING_AGG(a.nome, ', ')
            FROM livros_autores la
            INNER JOIN autores a ON la.autor_id = a.id
            WHERE la.livro_id = l.id
        ) as autores,
        -- Usar subquery para avaliações
        COALESCE((
            SELECT ROUND(AVG(av.nota), 2)
            FROM avaliacoes av
            WHERE av.livro_id = l.id
        ), 0) as media_avaliacoes,
        (
            SELECT COUNT(*)
            FROM avaliacoes av
            WHERE av.livro_id = l.id
        ) as total_avaliacoes,
        l.data_publicacao,
        l.capa_url,
        l.numero_paginas,
        l.preco
    FROM livros l
    LEFT JOIN categorias c ON l.categoria_id = c.id
    WHERE l.ativo = true
      AND (p_termo IS NULL OR (
          l.titulo ILIKE '%' || p_termo || '%' 
          OR l.descricao ILIKE '%' || p_termo || '%'
          OR EXISTS (
              SELECT 1 FROM livros_autores la2 
              INNER JOIN autores a2 ON la2.autor_id = a2.id 
              WHERE la2.livro_id = l.id AND a2.nome ILIKE '%' || p_termo || '%'
          )
      ))
      AND (p_categoria_id IS NULL OR l.categoria_id = p_categoria_id)
      AND (p_autor_id IS NULL OR EXISTS (
          SELECT 1 FROM livros_autores la3 
          WHERE la3.livro_id = l.id AND la3.autor_id = p_autor_id
      ))
      AND (p_ano_inicio IS NULL OR EXTRACT(YEAR FROM l.data_publicacao) >= p_ano_inicio)
      AND (p_ano_fim IS NULL OR EXTRACT(YEAR FROM l.data_publicacao) <= p_ano_fim)
      AND (p_idioma IS NULL OR l.idioma = p_idioma)
      AND (p_nota_minima IS NULL OR COALESCE((
          SELECT ROUND(AVG(av2.nota), 2)
          FROM avaliacoes av2
          WHERE av2.livro_id = l.id
      ), 0) >= p_nota_minima)
    ORDER BY 
        CASE 
            WHEN p_ordenar_por = 'titulo' AND p_ordem = 'ASC' THEN l.titulo
        END ASC,
        CASE 
            WHEN p_ordenar_por = 'titulo' AND p_ordem = 'DESC' THEN l.titulo
        END DESC,
        CASE 
            WHEN p_ordenar_por = 'data' AND p_ordem = 'ASC' THEN l.data_publicacao
        END ASC,
        CASE 
            WHEN p_ordenar_por = 'data' AND p_ordem = 'DESC' THEN l.data_publicacao
        END DESC,
        CASE 
            WHEN p_ordenar_por = 'avaliacao' AND p_ordem = 'ASC' THEN COALESCE((
                SELECT ROUND(AVG(av3.nota), 2)
                FROM avaliacoes av3
                WHERE av3.livro_id = l.id
            ), 0)
        END ASC,
        CASE 
            WHEN p_ordenar_por = 'avaliacao' AND p_ordem = 'DESC' THEN COALESCE((
                SELECT ROUND(AVG(av4.nota), 2)
                FROM avaliacoes av4
                WHERE av4.livro_id = l.id
            ), 0)
        END DESC
    LIMIT p_limite OFFSET p_offset;
END;
$$ LANGUAGE plpgsql;

-- Function para obter recomendações de livros para um usuário
CREATE OR REPLACE FUNCTION recomendar_livros(p_usuario_id UUID, p_limite INTEGER DEFAULT 10)
RETURNS TABLE (
    id UUID,
    titulo VARCHAR(300),
    categoria_nome VARCHAR(100),
    autores TEXT,
    media_avaliacoes NUMERIC,
    motivo_recomendacao TEXT
) AS $$
BEGIN
    RETURN QUERY
    -- Recomendações baseadas em categorias dos livros bem avaliados pelo usuário
    SELECT 
        l.id,
        l.titulo,
        c.nome as categoria_nome,
        STRING_AGG(DISTINCT a.nome, ', ') as autores,
        COALESCE(ROUND(AVG(av.nota), 2), 0) as media_avaliacoes,
        'Baseado em suas categorias favoritas' as motivo_recomendacao
    FROM livros l
    INNER JOIN categorias c ON l.categoria_id = c.id
    LEFT JOIN livros_autores la ON l.id = la.livro_id
    LEFT JOIN autores a ON la.autor_id = a.id
    LEFT JOIN avaliacoes av ON l.id = av.livro_id
    WHERE l.ativo = true
      AND l.categoria_id IN (
          -- Categorias dos livros bem avaliados pelo usuário (nota >= 4)
          SELECT DISTINCT li.categoria_id
          FROM avaliacoes av2
          INNER JOIN livros li ON av2.livro_id = li.id
          WHERE av2.usuario_id = p_usuario_id AND av2.nota >= 4
      )
      AND l.id NOT IN (
          -- Excluir livros já lidos ou na lista do usuário
          SELECT livro_id FROM leituras WHERE usuario_id = p_usuario_id
      )
      AND l.id NOT IN (
          -- Excluir livros já avaliados pelo usuário
          SELECT livro_id FROM avaliacoes WHERE usuario_id = p_usuario_id
      )
    GROUP BY l.id, l.titulo, c.nome
    HAVING AVG(av.nota) >= 3.5 -- Apenas livros bem avaliados
    
    UNION
    
    -- Recomendações baseadas em autores dos livros favoritos
    SELECT 
        l.id,
        l.titulo,
        c.nome as categoria_nome,
        STRING_AGG(DISTINCT a.nome, ', ') as autores,
        COALESCE(ROUND(AVG(av.nota), 2), 0) as media_avaliacoes,
        'Baseado em seus autores favoritos' as motivo_recomendacao
    FROM livros l
    INNER JOIN categorias c ON l.categoria_id = c.id
    INNER JOIN livros_autores la ON l.id = la.livro_id
    INNER JOIN autores a ON la.autor_id = a.id
    LEFT JOIN avaliacoes av ON l.id = av.livro_id
    WHERE l.ativo = true
      AND a.id IN (
          -- Autores dos livros favoritos do usuário
          SELECT DISTINCT la2.autor_id
          FROM favoritos f
          INNER JOIN livros_autores la2 ON f.livro_id = la2.livro_id
          WHERE f.usuario_id = p_usuario_id
      )
      AND l.id NOT IN (
          SELECT livro_id FROM leituras WHERE usuario_id = p_usuario_id
      )
      AND l.id NOT IN (
          SELECT livro_id FROM avaliacoes WHERE usuario_id = p_usuario_id
      )
    GROUP BY l.id, l.titulo, c.nome
    HAVING AVG(av.nota) >= 3.5
    
    ORDER BY media_avaliacoes DESC
    LIMIT p_limite;
END;
$$ LANGUAGE plpgsql;

-- Function para atualizar progresso de leitura
CREATE OR REPLACE FUNCTION atualizar_progresso_leitura(
    p_usuario_id UUID,
    p_livro_id UUID,
    p_progresso INTEGER,
    p_notas TEXT DEFAULT NULL
)
RETURNS BOOLEAN AS $$
DECLARE
    leitura_existe BOOLEAN;
BEGIN
    -- Verificar se a leitura já existe
    SELECT EXISTS(
        SELECT 1 FROM leituras 
        WHERE usuario_id = p_usuario_id AND livro_id = p_livro_id
    ) INTO leitura_existe;
    
    IF leitura_existe THEN
        -- Atualizar leitura existente
        UPDATE leituras 
        SET 
            progresso = p_progresso,
            notas_pessoais = COALESCE(p_notas, notas_pessoais),
            status = CASE 
                WHEN p_progresso = 0 THEN 'Não lido'
                WHEN p_progresso > 0 AND p_progresso < 100 THEN 'Lendo'
                WHEN p_progresso = 100 THEN 'Lido'
                ELSE status
            END,
            data_inicio = CASE 
                WHEN data_inicio IS NULL AND p_progresso > 0 THEN CURRENT_DATE
                ELSE data_inicio
            END,
            data_fim = CASE 
                WHEN p_progresso = 100 THEN CURRENT_DATE
                WHEN p_progresso < 100 THEN NULL
                ELSE data_fim
            END,
            updated_at = CURRENT_TIMESTAMP
        WHERE usuario_id = p_usuario_id AND livro_id = p_livro_id;
    ELSE
        -- Criar nova leitura
        INSERT INTO leituras (usuario_id, livro_id, progresso, notas_pessoais, status, data_inicio)
        VALUES (
            p_usuario_id, 
            p_livro_id, 
            p_progresso, 
            p_notas,
            CASE 
                WHEN p_progresso = 0 THEN 'Não lido'
                WHEN p_progresso > 0 AND p_progresso < 100 THEN 'Lendo'
                WHEN p_progresso = 100 THEN 'Lido'
            END,
            CASE WHEN p_progresso > 0 THEN CURRENT_DATE ELSE NULL END
        );
    END IF;
    
    RETURN TRUE;
EXCEPTION
    WHEN OTHERS THEN
        RETURN FALSE;
END;
$$ LANGUAGE plpgsql;

-- Function para calcular métricas de leitura mensal
CREATE OR REPLACE FUNCTION metricas_leitura_mensal(p_ano INTEGER, p_mes INTEGER)
RETURNS JSON AS $$
DECLARE
    metricas JSON;
BEGIN
    SELECT json_build_object(
        'ano', p_ano,
        'mes', p_mes,
        'livros_lidos', COUNT(DISTINCT l.id),
        'usuarios_ativos', COUNT(DISTINCT l.usuario_id),
        'total_paginas', COALESCE(SUM(li.numero_paginas), 0),
        'media_paginas_por_usuario', COALESCE(ROUND(AVG(li.numero_paginas), 0), 0),
        'categoria_mais_lida', (
            SELECT c.nome
            FROM leituras l2
            INNER JOIN livros li2 ON l2.livro_id = li2.id
            INNER JOIN categorias c ON li2.categoria_id = c.id
            WHERE EXTRACT(YEAR FROM l2.data_fim) = p_ano
              AND EXTRACT(MONTH FROM l2.data_fim) = p_mes
              AND l2.status = 'Lido'
            GROUP BY c.nome
            ORDER BY COUNT(*) DESC
            LIMIT 1
        ),
        'media_avaliacoes_mes', COALESCE(ROUND(AVG(av.nota), 2), 0)
    ) INTO metricas
    FROM leituras l
    INNER JOIN livros li ON l.livro_id = li.id
    LEFT JOIN avaliacoes av ON l.livro_id = av.livro_id AND l.usuario_id = av.usuario_id
    WHERE EXTRACT(YEAR FROM l.data_fim) = p_ano
      AND EXTRACT(MONTH FROM l.data_fim) = p_mes
      AND l.status = 'Lido';
    
    RETURN COALESCE(metricas, '{}'::json);
END;
$$ LANGUAGE plpgsql;

-- Function para verificar disponibilidade de título/ISBN
CREATE OR REPLACE FUNCTION verificar_livro_duplicado(
    p_titulo VARCHAR(300),
    p_isbn_13 VARCHAR(13) DEFAULT NULL,
    p_excluir_id UUID DEFAULT NULL
)
RETURNS JSON AS $$
DECLARE
    resultado JSON;
    titulo_existe BOOLEAN := FALSE;
    isbn_existe BOOLEAN := FALSE;
    livro_similar JSON;
BEGIN
    -- Verificar título similar
    SELECT EXISTS(
        SELECT 1 FROM livros 
        WHERE LOWER(titulo) = LOWER(p_titulo)
          AND ativo = true
          AND (p_excluir_id IS NULL OR id != p_excluir_id)
    ) INTO titulo_existe;
    
    -- Verificar ISBN duplicado
    IF p_isbn_13 IS NOT NULL THEN
        SELECT EXISTS(
            SELECT 1 FROM livros 
            WHERE isbn_13 = p_isbn_13
              AND ativo = true
              AND (p_excluir_id IS NULL OR id != p_excluir_id)
        ) INTO isbn_existe;
    END IF;
    
    -- Se existe duplicata, buscar informações do livro similar
    IF titulo_existe OR isbn_existe THEN
        SELECT json_build_object(
            'id', l.id,
            'titulo', l.titulo,
            'isbn_13', l.isbn_13,
            'autores', STRING_AGG(a.nome, ', '),
            'categoria', c.nome,
            'data_publicacao', l.data_publicacao
        ) INTO livro_similar
        FROM livros l
        LEFT JOIN livros_autores la ON l.id = la.livro_id
        LEFT JOIN autores a ON la.autor_id = a.id
        LEFT JOIN categorias c ON l.categoria_id = c.id
        WHERE (
            (LOWER(l.titulo) = LOWER(p_titulo)) OR 
            (p_isbn_13 IS NOT NULL AND l.isbn_13 = p_isbn_13)
        )
        AND l.ativo = true
        AND (p_excluir_id IS NULL OR l.id != p_excluir_id)
        GROUP BY l.id, l.titulo, l.isbn_13, c.nome, l.data_publicacao
        LIMIT 1;
    END IF;
    
    SELECT json_build_object(
        'titulo_existe', titulo_existe,
        'isbn_existe', isbn_existe,
        'tem_duplicata', titulo_existe OR isbn_existe,
        'livro_similar', livro_similar
    ) INTO resultado;
    
    RETURN resultado;
END;
$$ LANGUAGE plpgsql;