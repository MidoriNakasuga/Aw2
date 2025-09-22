-- Views para facilitar consultas no Sistema de Livros

-- View para livros com informações completas
CREATE VIEW view_livros_completos AS
SELECT 
    l.id,
    l.titulo,
    l.subtitulo,
    l.descricao,
    l.isbn_13,
    l.data_publicacao,
    l.numero_paginas,
    l.idioma,
    l.capa_url,
    l.preco,
    c.nome as categoria_nome,
    c.cor as categoria_cor,
    e.nome as editora_nome,
    u.nome as usuario_cadastro,
    l.ativo,
    l.created_at,
    l.updated_at,
    -- Média de avaliações usando subquery para evitar Cartesian product
    COALESCE((
        SELECT ROUND(AVG(av.nota), 2)
        FROM avaliacoes av
        WHERE av.livro_id = l.id
    ), 0) as media_avaliacoes,
    -- Contagem total de avaliações usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM avaliacoes av
        WHERE av.livro_id = l.id
    ), 0) as total_avaliacoes,
    -- Contagem de leituras usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM leituras le
        WHERE le.livro_id = l.id
    ), 0) as total_leituras
FROM livros l
LEFT JOIN categorias c ON l.categoria_id = c.id
LEFT JOIN editoras e ON l.editora_id = e.id
LEFT JOIN usuarios u ON l.usuario_cadastro_id = u.id
WHERE l.ativo = true;

-- View para autores com contagem de livros
CREATE VIEW view_autores_estatisticas AS
SELECT 
    a.id,
    a.nome,
    a.biografia,
    a.data_nascimento,
    a.data_morte,
    a.nacionalidade,
    a.foto_url,
    COUNT(la.livro_id) as total_livros,
    a.created_at,
    a.updated_at
FROM autores a
LEFT JOIN livros_autores la ON a.id = la.autor_id
LEFT JOIN livros l ON la.livro_id = l.id AND l.ativo = true
GROUP BY a.id, a.nome, a.biografia, a.data_nascimento, a.data_morte, 
         a.nacionalidade, a.foto_url, a.created_at, a.updated_at;

-- View para categorias com estatísticas
CREATE VIEW view_categorias_estatisticas AS
SELECT 
    c.id,
    c.nome,
    c.descricao,
    c.cor,
    -- Contagem de livros usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM livros l
        WHERE l.categoria_id = c.id AND l.ativo = true
    ), 0) as total_livros,
    -- Média de avaliações usando subquery
    COALESCE((
        SELECT ROUND(AVG(av.nota), 2)
        FROM avaliacoes av
        INNER JOIN livros l ON av.livro_id = l.id
        WHERE l.categoria_id = c.id AND l.ativo = true
    ), 0) as media_avaliacoes_categoria,
    c.created_at,
    c.updated_at
FROM categorias c;

-- View para usuários com estatísticas de leitura
CREATE VIEW view_usuarios_estatisticas AS
SELECT 
    u.id,
    u.nome,
    u.email,
    u.data_cadastro,
    u.data_ultimo_login,
    -- Contagem de livros lidos usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM leituras l
        WHERE l.usuario_id = u.id AND l.status = 'Lido'
    ), 0) as total_livros_lidos,
    -- Contagem de avaliações usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM avaliacoes av
        WHERE av.usuario_id = u.id
    ), 0) as total_avaliacoes,
    -- Contagem de favoritos usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM favoritos f
        WHERE f.usuario_id = u.id
    ), 0) as total_favoritos,
    -- Média de notas usando subquery para evitar Cartesian product
    COALESCE((
        SELECT ROUND(AVG(av.nota), 2)
        FROM avaliacoes av
        WHERE av.usuario_id = u.id
    ), 0) as media_notas_dadas,
    u.ativo
FROM usuarios u
WHERE u.ativo = true;

-- View para livros mais bem avaliados
CREATE VIEW view_livros_top_rated AS
SELECT 
    l.id,
    l.titulo,
    c.nome as categoria,
    ROUND(AVG(av.nota), 2) as media_avaliacoes,
    COUNT(av.id) as total_avaliacoes,
    l.capa_url
FROM livros l
INNER JOIN avaliacoes av ON l.id = av.livro_id
LEFT JOIN categorias c ON l.categoria_id = c.id
WHERE l.ativo = true
GROUP BY l.id, l.titulo, c.nome, l.capa_url
HAVING COUNT(av.id) >= 3 -- Pelo menos 3 avaliações
ORDER BY ROUND(AVG(av.nota), 2) DESC, COUNT(av.id) DESC;

-- View para livros mais lidos
CREATE VIEW view_livros_mais_lidos AS
SELECT 
    l.id,
    l.titulo,
    c.nome as categoria,
    -- Contagem de leituras usando subquery para evitar Cartesian product
    (
        SELECT COUNT(*)
        FROM leituras le
        WHERE le.livro_id = l.id AND le.status = 'Lido'
    ) as total_leituras,
    -- Média de avaliações usando subquery
    COALESCE((
        SELECT ROUND(AVG(av.nota), 2)
        FROM avaliacoes av
        WHERE av.livro_id = l.id
    ), 0) as media_avaliacoes,
    l.capa_url
FROM livros l
LEFT JOIN categorias c ON l.categoria_id = c.id
WHERE l.ativo = true
  AND EXISTS (SELECT 1 FROM leituras le WHERE le.livro_id = l.id AND le.status = 'Lido')
ORDER BY (
    SELECT COUNT(*)
    FROM leituras le
    WHERE le.livro_id = l.id AND le.status = 'Lido'
) DESC;

-- View para dashboard do usuário
CREATE VIEW view_dashboard_usuario AS
SELECT 
    u.id as usuario_id,
    u.nome,
    -- Livros sendo lidos atualmente usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM leituras l
        WHERE l.usuario_id = u.id AND l.status = 'Lendo'
    ), 0) as livros_lendo,
    -- Livros lidos este ano usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM leituras l
        WHERE l.usuario_id = u.id 
          AND l.status = 'Lido' 
          AND EXTRACT(YEAR FROM l.data_fim) = EXTRACT(YEAR FROM CURRENT_DATE)
    ), 0) as livros_lidos_ano,
    -- Total de livros lidos usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM leituras l
        WHERE l.usuario_id = u.id AND l.status = 'Lido'
    ), 0) as total_livros_lidos,
    -- Lista de "para ler" usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM leituras l
        WHERE l.usuario_id = u.id AND l.status = 'Para ler'
    ), 0) as lista_para_ler,
    -- Avaliações dadas usando subquery
    COALESCE((
        SELECT COUNT(*)
        FROM avaliacoes av
        WHERE av.usuario_id = u.id
    ), 0) as total_avaliacoes,
    -- Média das avaliações dadas pelo usuário usando subquery para evitar Cartesian product
    COALESCE((
        SELECT ROUND(AVG(av.nota), 2)
        FROM avaliacoes av
        WHERE av.usuario_id = u.id
    ), 0) as media_avaliacoes_usuario
FROM usuarios u
WHERE u.ativo = true;

-- View para relatório mensal de leituras
CREATE VIEW view_leituras_mensais AS
SELECT 
    EXTRACT(YEAR FROM l.data_fim) as ano,
    EXTRACT(MONTH FROM l.data_fim) as mes,
    COUNT(*) as total_livros_lidos,
    COUNT(DISTINCT l.usuario_id) as usuarios_ativos,
    ROUND(AVG(li.numero_paginas), 0) as media_paginas_lidas
FROM leituras l
INNER JOIN livros li ON l.livro_id = li.id
WHERE l.status = 'Lido' 
  AND l.data_fim IS NOT NULL
  AND l.data_fim >= DATE_TRUNC('month', CURRENT_DATE - INTERVAL '12 months')
GROUP BY EXTRACT(YEAR FROM l.data_fim), EXTRACT(MONTH FROM l.data_fim)
ORDER BY ano DESC, mes DESC;