# 📊 Tutorial 11: Dashboard de Estatísticas

Este tutorial explica como implementar um dashboard completo de estatísticas, fornecendo insights valiosos sobre hábitos de leitura, performance da biblioteca e engajamento dos usuários.

## 🎯 O que você vai aprender

- Criar dashboard personalizado para cada usuário
- Exibir estatísticas de leitura e progresso
- Gerar gráficos e visualizações interativas
- Comparar performance com outros usuários
- Acompanhar metas e conquistas
- Relatórios mensais e anuais automatizados
- Sistema de badges e gamificação

## 📋 Pré-requisitos

- Sistema de usuários e leituras funcionando
- Views `view_usuarios_estatisticas` e `view_dashboard_usuario` criadas
- Dados de leituras e avaliações no sistema
- JavaScript para gráficos (Chart.js recomendado)

## 📈 1. Estrutura Principal do Dashboard

### Função PHP para Dados do Dashboard
```php
<?php
function buscarDadosDashboard($pdo, $usuario_id, $periodo = 'ano') {
    try {
        // Definir período
        $where_periodo = definirPeriodo($periodo);
        
        // Buscar estatísticas gerais
        $stats_gerais = buscarEstatisticasGerais($pdo, $usuario_id, $where_periodo);
        
        // Buscar progresso de leitura
        $progresso_leitura = buscarProgressoLeitura($pdo, $usuario_id, $where_periodo);
        
        // Buscar categorias favoritas
        $categorias_favoritas = buscarCategoriasFavoritas($pdo, $usuario_id, $where_periodo);
        
        // Buscar autores favoritos
        $autores_favoritos = buscarAutoresFavoritos($pdo, $usuario_id, $where_periodo);
        
        // Buscar atividade mensal
        $atividade_mensal = buscarAtividadeMensal($pdo, $usuario_id);
        
        // Buscar conquistas
        $conquistas = verificarConquistas($pdo, $usuario_id);
        
        // Buscar metas
        $metas = buscarMetasUsuario($pdo, $usuario_id, date('Y'));
        
        // Comparação com outros usuários
        $comparacao = compararComOutrosUsuarios($pdo, $usuario_id, $where_periodo);
        
        return [
            'sucesso' => true,
            'stats_gerais' => $stats_gerais,
            'progresso_leitura' => $progresso_leitura,
            'categorias_favoritas' => $categorias_favoritas,
            'autores_favoritos' => $autores_favoritos,
            'atividade_mensal' => $atividade_mensal,
            'conquistas' => $conquistas,
            'metas' => $metas,
            'comparacao' => $comparacao,
            'periodo' => $periodo
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao buscar dados: ' . $e->getMessage()];
    }
}

function definirPeriodo($periodo) {
    switch ($periodo) {
        case 'mes':
            return "AND EXTRACT(YEAR FROM data_fim) = EXTRACT(YEAR FROM CURRENT_DATE) 
                    AND EXTRACT(MONTH FROM data_fim) = EXTRACT(MONTH FROM CURRENT_DATE)";
        case 'trimestre':
            return "AND EXTRACT(YEAR FROM data_fim) = EXTRACT(YEAR FROM CURRENT_DATE)
                    AND EXTRACT(QUARTER FROM data_fim) = EXTRACT(QUARTER FROM CURRENT_DATE)";
        case '6meses':
            return "AND data_fim >= CURRENT_DATE - INTERVAL '6 months'";
        case 'ano':
        default:
            return "AND EXTRACT(YEAR FROM data_fim) = EXTRACT(YEAR FROM CURRENT_DATE)";
    }
}

function buscarEstatisticasGerais($pdo, $usuario_id, $where_periodo) {
    $stmt = $pdo->prepare("
        SELECT 
            COUNT(CASE WHEN l.status = 'Lido' $where_periodo THEN 1 END) as livros_lidos,
            COUNT(CASE WHEN l.status = 'Lendo' THEN 1 END) as livros_lendo,
            COUNT(CASE WHEN l.status = 'Para ler' THEN 1 END) as lista_para_ler,
            COUNT(CASE WHEN l.status = 'Abandonado' THEN 1 END) as livros_abandonados,
            
            COALESCE(SUM(CASE WHEN l.status = 'Lido' $where_periodo THEN li.numero_paginas END), 0) as total_paginas_lidas,
            COALESCE(AVG(CASE WHEN l.status = 'Lido' $where_periodo AND li.numero_paginas > 0 THEN li.numero_paginas END), 0) as media_paginas_por_livro,
            
            COUNT(DISTINCT CASE WHEN l.status = 'Lido' $where_periodo THEN c.id END) as categorias_exploradas,
            COUNT(DISTINCT CASE WHEN l.status = 'Lido' $where_periodo THEN au.id END) as autores_diferentes,
            
            -- Tempo médio de leitura
            ROUND(AVG(CASE 
                WHEN l.status = 'Lido' AND l.data_inicio IS NOT NULL AND l.data_fim IS NOT NULL $where_periodo
                THEN EXTRACT(EPOCH FROM (l.data_fim - l.data_inicio)) / 86400
            END), 1) as media_dias_leitura,
            
            -- Avaliações dadas
            COUNT(CASE WHEN av.data_avaliacao::date >= CURRENT_DATE - INTERVAL '1 year' THEN 1 END) as avaliacoes_dadas,
            COALESCE(AVG(av.nota), 0) as media_notas_dadas
            
        FROM leituras l
        INNER JOIN livros li ON l.livro_id = li.id
        LEFT JOIN categorias c ON li.categoria_id = c.id
        LEFT JOIN livros_autores la ON li.id = la.livro_id
        LEFT JOIN autores au ON la.autor_id = au.id
        LEFT JOIN avaliacoes av ON l.livro_id = av.livro_id AND l.usuario_id = av.usuario_id
        WHERE l.usuario_id = ?
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetch();
}

function buscarProgressoLeitura($pdo, $usuario_id, $where_periodo) {
    $stmt = $pdo->prepare("
        SELECT 
            l.livro_id,
            li.titulo,
            li.capa_url,
            li.numero_paginas,
            l.progresso,
            l.data_inicio,
            l.status,
            STRING_AGG(DISTINCT a.nome, ', ') as autores,
            -- Páginas lidas estimadas
            CASE 
                WHEN li.numero_paginas > 0 THEN ROUND((l.progresso / 100.0) * li.numero_paginas)
                ELSE 0
            END as paginas_lidas,
            -- Páginas restantes
            CASE 
                WHEN li.numero_paginas > 0 THEN li.numero_paginas - ROUND((l.progresso / 100.0) * li.numero_paginas)
                ELSE 0
            END as paginas_restantes,
            -- Estimativa de tempo restante (baseado no ritmo atual)
            CASE 
                WHEN l.data_inicio IS NOT NULL AND l.progresso > 0 AND li.numero_paginas > 0
                THEN ROUND(
                    (li.numero_paginas - ROUND((l.progresso / 100.0) * li.numero_paginas)) / 
                    NULLIF(ROUND((l.progresso / 100.0) * li.numero_paginas) / 
                    GREATEST(1, EXTRACT(EPOCH FROM (CURRENT_DATE - l.data_inicio)) / 86400), 0)
                )
                ELSE NULL
            END as dias_estimados_restantes
            
        FROM leituras l
        INNER JOIN livros li ON l.livro_id = li.id
        LEFT JOIN livros_autores la ON li.id = la.livro_id
        LEFT JOIN autores a ON la.autor_id = a.id
        WHERE l.usuario_id = ? AND l.status = 'Lendo'
        GROUP BY l.livro_id, li.titulo, li.capa_url, li.numero_paginas, l.progresso, l.data_inicio, l.status
        ORDER BY l.updated_at DESC
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetchAll();
}

function buscarCategoriasFavoritas($pdo, $usuario_id, $where_periodo) {
    $stmt = $pdo->prepare("
        SELECT 
            c.nome,
            c.cor,
            COUNT(l.id) as total_livros,
            AVG(av.nota) as media_avaliacao,
            COUNT(av.id) as total_avaliacoes
        FROM categorias c
        INNER JOIN livros li ON c.id = li.categoria_id
        INNER JOIN leituras l ON li.id = l.livro_id
        LEFT JOIN avaliacoes av ON li.id = av.livro_id AND l.usuario_id = av.usuario_id
        WHERE l.usuario_id = ? AND l.status = 'Lido' $where_periodo
        GROUP BY c.id, c.nome, c.cor
        ORDER BY total_livros DESC, media_avaliacao DESC
        LIMIT 8
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetchAll();
}

function buscarAutoresFavoritos($pdo, $usuario_id, $where_periodo) {
    $stmt = $pdo->prepare("
        SELECT 
            a.nome,
            a.nacionalidade,
            a.foto_url,
            COUNT(DISTINCT l.livro_id) as livros_lidos,
            AVG(av.nota) as media_avaliacao,
            COUNT(av.id) as total_avaliacoes,
            SUM(li.numero_paginas) as total_paginas
        FROM autores a
        INNER JOIN livros_autores la ON a.id = la.autor_id
        INNER JOIN livros li ON la.livro_id = li.id
        INNER JOIN leituras l ON li.id = l.livro_id
        LEFT JOIN avaliacoes av ON li.id = av.livro_id AND l.usuario_id = av.usuario_id
        WHERE l.usuario_id = ? AND l.status = 'Lido' $where_periodo
        GROUP BY a.id, a.nome, a.nacionalidade, a.foto_url
        ORDER BY livros_lidos DESC, media_avaliacao DESC
        LIMIT 10
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetchAll();
}

function buscarAtividadeMensal($pdo, $usuario_id) {
    $stmt = $pdo->prepare("
        SELECT 
            DATE_TRUNC('month', data_fim) as mes,
            COUNT(*) as livros_lidos,
            SUM(li.numero_paginas) as paginas_lidas,
            AVG(EXTRACT(EPOCH FROM (data_fim - data_inicio)) / 86400) as media_dias_por_livro
        FROM leituras l
        INNER JOIN livros li ON l.livro_id = li.id
        WHERE l.usuario_id = ? 
          AND l.status = 'Lido' 
          AND data_fim >= CURRENT_DATE - INTERVAL '12 months'
          AND data_inicio IS NOT NULL
          AND data_fim IS NOT NULL
        GROUP BY DATE_TRUNC('month', data_fim)
        ORDER BY mes DESC
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetchAll();
}
?>
```

## 🎨 2. Interface HTML do Dashboard

### Template Principal do Dashboard
```html
<!-- dashboard.php -->
<?php 
$dashboard = buscarDadosDashboard($pdo, $usuario_logado['id'], $_GET['periodo'] ?? 'ano');
$dados = $dashboard; // Simplificar acesso
?>

<div class="dashboard-container">
    <!-- Header do Dashboard -->
    <div class="dashboard-header">
        <h1>📊 Meu Dashboard de Leituras</h1>
        
        <!-- Seletor de Período -->
        <div class="periodo-selector">
            <label>Período:</label>
            <select onchange="alterarPeriodo(this.value)" id="selector-periodo">
                <option value="mes" <?= $_GET['periodo'] == 'mes' ? 'selected' : '' ?>>Este mês</option>
                <option value="trimestre" <?= $_GET['periodo'] == 'trimestre' ? 'selected' : '' ?>>Este trimestre</option>
                <option value="6meses" <?= $_GET['periodo'] == '6meses' ? 'selected' : '' ?>>Últimos 6 meses</option>
                <option value="ano" <?= ($_GET['periodo'] ?? 'ano') == 'ano' ? 'selected' : '' ?>>Este ano</option>
            </select>
        </div>
    </div>

    <!-- Cards de Estatísticas Principais -->
    <div class="stats-cards">
        <div class="stat-card livros-lidos">
            <div class="stat-icon">📚</div>
            <div class="stat-content">
                <div class="stat-number"><?= number_format($dados['stats_gerais']['livros_lidos']) ?></div>
                <div class="stat-label">Livros Lidos</div>
                <div class="stat-trend">
                    <?php if ($dados['stats_gerais']['livros_lidos'] > 0): ?>
                    <small>+<?= $dados['stats_gerais']['livros_lidos'] ?> no período</small>
                    <?php endif; ?>
                </div>
            </div>
        </div>

        <div class="stat-card paginas-lidas">
            <div class="stat-icon">📄</div>
            <div class="stat-content">
                <div class="stat-number"><?= number_format($dados['stats_gerais']['total_paginas_lidas']) ?></div>
                <div class="stat-label">Páginas Lidas</div>
                <div class="stat-trend">
                    <?php if ($dados['stats_gerais']['media_paginas_por_livro'] > 0): ?>
                    <small>Média: <?= number_format($dados['stats_gerais']['media_paginas_por_livro'], 0) ?> páginas/livro</small>
                    <?php endif; ?>
                </div>
            </div>
        </div>

        <div class="stat-card tempo-leitura">
            <div class="stat-icon">⏱️</div>
            <div class="stat-content">
                <div class="stat-number"><?= number_format($dados['stats_gerais']['media_dias_leitura'] ?? 0, 1) ?></div>
                <div class="stat-label">Dias Médios/Livro</div>
                <div class="stat-trend">
                    <?php if ($dados['stats_gerais']['media_dias_leitura'] > 0): ?>
                    <small>Tempo médio de leitura</small>
                    <?php endif; ?>
                </div>
            </div>
        </div>

        <div class="stat-card diversidade">
            <div class="stat-icon">🌟</div>
            <div class="stat-content">
                <div class="stat-number"><?= $dados['stats_gerais']['categorias_exploradas'] ?></div>
                <div class="stat-label">Categorias Exploradas</div>
                <div class="stat-trend">
                    <small><?= $dados['stats_gerais']['autores_diferentes'] ?> autores diferentes</small>
                </div>
            </div>
        </div>
    </div>

    <!-- Metas do Ano -->
    <?php if (!empty($dados['metas'])): ?>
    <div class="metas-section">
        <h2>🎯 Minhas Metas <?= date('Y') ?></h2>
        <div class="metas-container">
            <?php foreach ($dados['metas'] as $meta): ?>
            <div class="meta-card">
                <div class="meta-header">
                    <h3><?= $meta['tipo'] == 'livros' ? 'Meta de Livros' : 'Meta de Páginas' ?></h3>
                    <div class="meta-progresso">
                        <?= $meta['atual'] ?> / <?= $meta['objetivo'] ?>
                    </div>
                </div>
                
                <div class="meta-barra">
                    <div class="progresso-fill" style="width: <?= min(100, ($meta['atual'] / $meta['objetivo']) * 100) ?>%"></div>
                </div>
                
                <div class="meta-info">
                    <span class="porcentagem"><?= round(($meta['atual'] / $meta['objetivo']) * 100, 1) ?>%</span>
                    <?php if ($meta['atual'] >= $meta['objetivo']): ?>
                    <span class="status-meta alcancada">✅ Meta alcançada!</span>
                    <?php else: ?>
                    <span class="status-meta">Faltam <?= $meta['objetivo'] - $meta['atual'] ?></span>
                    <?php endif; ?>
                </div>
            </div>
            <?php endforeach; ?>
        </div>
    </div>
    <?php endif; ?>

    <!-- Gráfico de Atividade -->
    <div class="graficos-section">
        <div class="grafico-container">
            <h2>📈 Atividade de Leitura (Últimos 12 meses)</h2>
            <canvas id="grafico-atividade" width="400" height="200"></canvas>
        </div>
    </div>

    <!-- Progresso Atual -->
    <?php if (!empty($dados['progresso_leitura'])): ?>
    <div class="progresso-section">
        <h2>📖 Lendo Atualmente</h2>
        <div class="livros-progresso">
            <?php foreach ($dados['progresso_leitura'] as $livro): ?>
            <div class="livro-progresso">
                <div class="livro-capa-pequena">
                    <?php if ($livro['capa_url']): ?>
                    <img src="<?= $livro['capa_url'] ?>" alt="<?= htmlspecialchars($livro['titulo']) ?>">
                    <?php else: ?>
                    <div class="capa-placeholder">📚</div>
                    <?php endif; ?>
                </div>
                
                <div class="livro-info">
                    <h4><?= htmlspecialchars($livro['titulo']) ?></h4>
                    <p class="autor"><?= htmlspecialchars($livro['autores']) ?></p>
                    
                    <div class="progresso-detalhes">
                        <div class="barra-progresso">
                            <div class="progresso-fill" style="width: <?= $livro['progresso'] ?>%"></div>
                        </div>
                        
                        <div class="progresso-info">
                            <span><?= $livro['progresso'] ?>%</span>
                            <?php if ($livro['numero_paginas']): ?>
                            <span>(<?= $livro['paginas_lidas'] ?> de <?= $livro['numero_paginas'] ?> páginas)</span>
                            <?php endif; ?>
                        </div>
                        
                        <?php if ($livro['dias_estimados_restantes']): ?>
                        <div class="estimativa">
                            <small>⏱️ ~<?= $livro['dias_estimados_restantes'] ?> dias para terminar</small>
                        </div>
                        <?php endif; ?>
                    </div>
                </div>
                
                <div class="livro-acoes">
                    <a href="controle_leitura.php?livro_id=<?= $livro['livro_id'] ?>" class="btn-atualizar">
                        Atualizar
                    </a>
                </div>
            </div>
            <?php endforeach; ?>
        </div>
    </div>
    <?php endif; ?>

    <!-- Categorias Favoritas -->
    <?php if (!empty($dados['categorias_favoritas'])): ?>
    <div class="categorias-section">
        <h2>📂 Suas Categorias Favoritas</h2>
        <div class="categorias-chart">
            <canvas id="grafico-categorias" width="300" height="300"></canvas>
        </div>
        <div class="categorias-lista">
            <?php foreach ($dados['categorias_favoritas'] as $categoria): ?>
            <div class="categoria-item">
                <div class="categoria-cor" style="background-color: <?= $categoria['cor'] ?? '#007bff' ?>"></div>
                <div class="categoria-info">
                    <strong><?= htmlspecialchars($categoria['nome']) ?></strong>
                    <span><?= $categoria['total_livros'] ?> livros</span>
                    <?php if ($categoria['media_avaliacao']): ?>
                    <div class="media-categoria">
                        ⭐ <?= number_format($categoria['media_avaliacao'], 1) ?>
                    </div>
                    <?php endif; ?>
                </div>
            </div>
            <?php endforeach; ?>
        </div>
    </div>
    <?php endif; ?>

    <!-- Autores Favoritos -->
    <?php if (!empty($dados['autores_favoritos'])): ?>
    <div class="autores-section">
        <h2>👨‍💼 Seus Autores Favoritos</h2>
        <div class="autores-grid">
            <?php foreach (array_slice($dados['autores_favoritos'], 0, 6) as $autor): ?>
            <div class="autor-card">
                <div class="autor-foto">
                    <?php if ($autor['foto_url']): ?>
                    <img src="<?= $autor['foto_url'] ?>" alt="<?= htmlspecialchars($autor['nome']) ?>">
                    <?php else: ?>
                    <div class="foto-placeholder">👤</div>
                    <?php endif; ?>
                </div>
                
                <div class="autor-info">
                    <h4><?= htmlspecialchars($autor['nome']) ?></h4>
                    <?php if ($autor['nacionalidade']): ?>
                    <p class="nacionalidade"><?= htmlspecialchars($autor['nacionalidade']) ?></p>
                    <?php endif; ?>
                    
                    <div class="autor-stats">
                        <span>📚 <?= $autor['livros_lidos'] ?> livros</span>
                        <?php if ($autor['media_avaliacao']): ?>
                        <span>⭐ <?= number_format($autor['media_avaliacao'], 1) ?></span>
                        <?php endif; ?>
                    </div>
                </div>
            </div>
            <?php endforeach; ?>
        </div>
    </div>
    <?php endif; ?>

    <!-- Conquistas -->
    <?php if (!empty($dados['conquistas'])): ?>
    <div class="conquistas-section">
        <h2>🏆 Suas Conquistas</h2>
        <div class="conquistas-grid">
            <?php foreach ($dados['conquistas'] as $conquista): ?>
            <div class="conquista-item <?= $conquista['conquistada'] ? 'conquistada' : 'pendente' ?>">
                <div class="conquista-icone"><?= $conquista['icone'] ?></div>
                <div class="conquista-info">
                    <h4><?= $conquista['titulo'] ?></h4>
                    <p><?= $conquista['descricao'] ?></p>
                    <?php if ($conquista['conquistada']): ?>
                    <div class="data-conquista">
                        <small>Conquistado em <?= date('d/m/Y', strtotime($conquista['data_conquista'])) ?></small>
                    </div>
                    <?php else: ?>
                    <div class="progresso-conquista">
                        <div class="barra-mini">
                            <div class="progresso-fill" style="width: <?= $conquista['progresso'] ?>%"></div>
                        </div>
                        <small><?= $conquista['atual'] ?> / <?= $conquista['objetivo'] ?></small>
                    </div>
                    <?php endif; ?>
                </div>
            </div>
            <?php endforeach; ?>
        </div>
    </div>
    <?php endif; ?>

    <!-- Comparação com Comunidade -->
    <?php if (!empty($dados['comparacao'])): ?>
    <div class="comparacao-section">
        <h2>🌟 Comparação com a Comunidade</h2>
        <div class="comparacao-grid">
            <div class="comparacao-item">
                <div class="comparacao-valor"><?= $dados['comparacao']['ranking_livros'] ?>º</div>
                <div class="comparacao-label">Posição em livros lidos</div>
                <div class="comparacao-contexto">
                    entre <?= number_format($dados['comparacao']['total_usuarios']) ?> usuários
                </div>
            </div>
            
            <div class="comparacao-item">
                <div class="comparacao-valor"><?= $dados['comparacao']['percentil'] ?>%</div>
                <div class="comparacao-label">Melhor que</div>
                <div class="comparacao-contexto">dos outros usuários</div>
            </div>
            
            <div class="comparacao-item">
                <div class="comparacao-valor"><?= $dados['comparacao']['media_comunidade'] ?></div>
                <div class="comparacao-label">Média da comunidade</div>
                <div class="comparacao-contexto">livros por ano</div>
            </div>
        </div>
    </div>
    <?php endif; ?>
</div>

<!-- Estilos CSS -->
<style>
.dashboard-container {
    max-width: 1200px;
    margin: 0 auto;
    padding: 20px;
}

.dashboard-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 30px;
    padding: 20px;
    background: white;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
}

.periodo-selector select {
    padding: 8px 15px;
    border: 2px solid #ddd;
    border-radius: 5px;
    font-size: 1em;
}

.stats-cards {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
    gap: 20px;
    margin-bottom: 30px;
}

.stat-card {
    background: white;
    padding: 25px;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    display: flex;
    align-items: center;
    gap: 20px;
    transition: transform 0.3s ease;
}

.stat-card:hover {
    transform: translateY(-2px);
}

.stat-icon {
    font-size: 2.5em;
    width: 70px;
    text-align: center;
}

.stat-content .stat-number {
    font-size: 2em;
    font-weight: bold;
    color: #2c3e50;
}

.stat-content .stat-label {
    color: #7f8c8d;
    margin: 5px 0;
}

.stat-content .stat-trend {
    font-size: 0.9em;
    color: #27ae60;
}

.metas-section {
    background: white;
    padding: 25px;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    margin-bottom: 30px;
}

.metas-container {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
    gap: 20px;
    margin-top: 20px;
}

.meta-card {
    background: #f8f9fa;
    padding: 20px;
    border-radius: 8px;
    border: 2px solid #e9ecef;
}

.meta-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 15px;
}

.meta-barra {
    height: 12px;
    background: #e9ecef;
    border-radius: 6px;
    overflow: hidden;
    margin-bottom: 10px;
}

.progresso-fill {
    height: 100%;
    background: linear-gradient(to right, #28a745, #20c997);
    transition: width 0.5s ease;
}

.meta-info {
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-size: 0.9em;
}

.status-meta.alcancada {
    color: #28a745;
    font-weight: bold;
}

.graficos-section {
    background: white;
    padding: 25px;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    margin-bottom: 30px;
}

.grafico-container {
    position: relative;
    height: 300px;
}

.progresso-section {
    background: white;
    padding: 25px;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    margin-bottom: 30px;
}

.livros-progresso {
    display: flex;
    flex-direction: column;
    gap: 20px;
    margin-top: 20px;
}

.livro-progresso {
    display: flex;
    align-items: center;
    gap: 20px;
    padding: 20px;
    background: #f8f9fa;
    border-radius: 8px;
}

.livro-capa-pequena {
    width: 60px;
    height: 80px;
    flex-shrink: 0;
}

.livro-capa-pequena img {
    width: 100%;
    height: 100%;
    object-fit: cover;
    border-radius: 4px;
}

.capa-placeholder {
    width: 100%;
    height: 100%;
    background: #dee2e6;
    display: flex;
    align-items: center;
    justify-content: center;
    border-radius: 4px;
    font-size: 1.5em;
}

.livro-info {
    flex: 1;
}

.livro-info h4 {
    margin: 0 0 5px 0;
    color: #2c3e50;
}

.livro-info .autor {
    color: #6c757d;
    margin: 0 0 15px 0;
    font-size: 0.9em;
}

.barra-progresso {
    height: 8px;
    background: #e9ecef;
    border-radius: 4px;
    overflow: hidden;
    margin-bottom: 8px;
}

.progresso-info {
    display: flex;
    justify-content: space-between;
    font-size: 0.9em;
    color: #6c757d;
    margin-bottom: 5px;
}

.estimativa {
    font-size: 0.8em;
    color: #007bff;
}

.btn-atualizar {
    background: #007bff;
    color: white;
    padding: 8px 16px;
    border-radius: 4px;
    text-decoration: none;
    font-size: 0.9em;
    transition: background 0.3s;
}

.btn-atualizar:hover {
    background: #0056b3;
}

.categorias-section, .autores-section, .conquistas-section, .comparacao-section {
    background: white;
    padding: 25px;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    margin-bottom: 30px;
}

.categorias-chart {
    display: flex;
    justify-content: center;
    margin: 20px 0;
}

.categorias-lista {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
    gap: 15px;
    margin-top: 20px;
}

.categoria-item {
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 15px;
    background: #f8f9fa;
    border-radius: 8px;
}

.categoria-cor {
    width: 20px;
    height: 20px;
    border-radius: 50%;
}

.autores-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
    gap: 20px;
    margin-top: 20px;
}

.autor-card {
    padding: 20px;
    background: #f8f9fa;
    border-radius: 8px;
    text-align: center;
}

.autor-foto {
    width: 80px;
    height: 80px;
    margin: 0 auto 15px;
    border-radius: 50%;
    overflow: hidden;
}

.autor-foto img {
    width: 100%;
    height: 100%;
    object-fit: cover;
}

.foto-placeholder {
    width: 100%;
    height: 100%;
    background: #dee2e6;
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 2em;
}

.autor-stats {
    display: flex;
    justify-content: center;
    gap: 15px;
    margin-top: 10px;
    font-size: 0.9em;
    color: #6c757d;
}

.conquistas-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
    gap: 20px;
    margin-top: 20px;
}

.conquista-item {
    display: flex;
    align-items: center;
    gap: 15px;
    padding: 20px;
    border-radius: 8px;
    transition: transform 0.3s ease;
}

.conquista-item.conquistada {
    background: #d4edda;
    border: 2px solid #28a745;
}

.conquista-item.pendente {
    background: #f8f9fa;
    border: 2px solid #dee2e6;
}

.conquista-item:hover {
    transform: translateY(-2px);
}

.conquista-icone {
    font-size: 2.5em;
    width: 60px;
    text-align: center;
}

.conquista-info h4 {
    margin: 0 0 5px 0;
    color: #2c3e50;
}

.conquista-info p {
    margin: 0 0 10px 0;
    color: #6c757d;
    font-size: 0.9em;
}

.barra-mini {
    height: 6px;
    background: #e9ecef;
    border-radius: 3px;
    overflow: hidden;
    margin: 5px 0;
}

.comparacao-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
    gap: 20px;
    margin-top: 20px;
}

.comparacao-item {
    text-align: center;
    padding: 20px;
    background: #f8f9fa;
    border-radius: 8px;
}

.comparacao-valor {
    font-size: 2.5em;
    font-weight: bold;
    color: #007bff;
    margin-bottom: 10px;
}

.comparacao-label {
    font-weight: 500;
    color: #2c3e50;
    margin-bottom: 5px;
}

.comparacao-contexto {
    font-size: 0.9em;
    color: #6c757d;
}

@media (max-width: 768px) {
    .dashboard-header {
        flex-direction: column;
        gap: 15px;
        text-align: center;
    }
    
    .stats-cards {
        grid-template-columns: 1fr;
    }
    
    .livro-progresso {
        flex-direction: column;
        text-align: center;
    }
    
    .autores-grid, .categorias-lista, .conquistas-grid, .comparacao-grid {
        grid-template-columns: 1fr;
    }
}
</style>

<!-- Scripts para Gráficos -->
<script src="https://cdn.jsdelivr.net/npm/chart.js"></script>
<script>
// Função para alterar período
function alterarPeriodo(periodo) {
    const url = new URL(window.location);
    url.searchParams.set('periodo', periodo);
    window.location = url;
}

// Dados dos gráficos passados do PHP
const atividadeData = <?= json_encode($dados['atividade_mensal']) ?>;
const categoriasData = <?= json_encode($dados['categorias_favoritas']) ?>;

// Gráfico de Atividade Mensal
const ctxAtividade = document.getElementById('grafico-atividade').getContext('2d');
const graficoAtividade = new Chart(ctxAtividade, {
    type: 'line',
    data: {
        labels: atividadeData.map(item => {
            const data = new Date(item.mes);
            return data.toLocaleDateString('pt-BR', { month: 'short', year: 'numeric' });
        }),
        datasets: [{
            label: 'Livros Lidos',
            data: atividadeData.map(item => item.livros_lidos),
            borderColor: '#007bff',
            backgroundColor: 'rgba(0, 123, 255, 0.1)',
            tension: 0.4,
            fill: true
        }]
    },
    options: {
        responsive: true,
        maintainAspectRatio: false,
        plugins: {
            legend: {
                display: false
            }
        },
        scales: {
            y: {
                beginAtZero: true,
                ticks: {
                    stepSize: 1
                }
            }
        }
    }
});

// Gráfico de Categorias (Pizza)
if (categoriasData.length > 0) {
    const ctxCategorias = document.getElementById('grafico-categorias').getContext('2d');
    const graficoCategorias = new Chart(ctxCategorias, {
        type: 'doughnut',
        data: {
            labels: categoriasData.map(item => item.nome),
            datasets: [{
                data: categoriasData.map(item => item.total_livros),
                backgroundColor: categoriasData.map(item => item.cor || '#007bff'),
                borderWidth: 2,
                borderColor: '#fff'
            }]
        },
        options: {
            responsive: true,
            maintainAspectRatio: false,
            plugins: {
                legend: {
                    position: 'bottom'
                }
            }
        }
    });
}

// Atualização automática a cada 5 minutos
setInterval(() => {
    location.reload();
}, 300000);
</script>
```

## 🎮 3. Sistema de Conquistas e Gamificação

### Função PHP para Verificar Conquistas
```php
<?php
function verificarConquistas($pdo, $usuario_id) {
    $conquistas_disponiveis = [
        [
            'id' => 'primeiro_livro',
            'titulo' => 'Primeiro Livro',
            'descricao' => 'Leu seu primeiro livro',
            'icone' => '🎉',
            'condicao' => 'livros_lidos >= 1',
            'objetivo' => 1
        ],
        [
            'id' => 'bibliofilo',
            'titulo' => 'Bibliófilo',
            'descricao' => 'Leu 10 livros',
            'icone' => '📚',
            'condicao' => 'livros_lidos >= 10',
            'objetivo' => 10
        ],
        [
            'id' => 'devorador_de_livros',
            'titulo' => 'Devorador de Livros',
            'descricao' => 'Leu 50 livros',
            'icone' => '🔥',
            'condicao' => 'livros_lidos >= 50',
            'objetivo' => 50
        ],
        [
            'id' => 'explorador_categorias',
            'titulo' => 'Explorador de Categorias',
            'descricao' => 'Leu livros de 5 categorias diferentes',
            'icone' => '🗺️',
            'condicao' => 'categorias_diferentes >= 5',
            'objetivo' => 5
        ],
        [
            'id' => 'critico_ativo',
            'titulo' => 'Crítico Ativo',
            'descricao' => 'Fez 20 avaliações',
            'icone' => '⭐',
            'condicao' => 'avaliacoes_feitas >= 20',
            'objetivo' => 20
        ],
        [
            'id' => 'leitor_rapido',
            'titulo' => 'Leitor Rápido',
            'descricao' => 'Terminou um livro em menos de 3 dias',
            'icone' => '⚡',
            'condicao' => 'menor_tempo_leitura <= 3',
            'objetivo' => 3
        ],
        [
            'id' => 'maratonista',
            'titulo' => 'Maratonista da Leitura',
            'descricao' => 'Leu mais de 10.000 páginas',
            'icone' => '🏃‍♂️',
            'condicao' => 'total_paginas >= 10000',
            'objetivo' => 10000
        ]
    ];
    
    // Buscar estatísticas do usuário
    $stats = buscarEstatisticasConquistas($pdo, $usuario_id);
    
    // Verificar conquistas conquistadas
    $stmt = $pdo->prepare("
        SELECT conquista_id, data_conquista 
        FROM conquistas_usuario 
        WHERE usuario_id = ?
    ");
    $stmt->execute([$usuario_id]);
    $conquistadas = [];
    while ($row = $stmt->fetch()) {
        $conquistadas[$row['conquista_id']] = $row['data_conquista'];
    }
    
    $resultado = [];
    
    foreach ($conquistas_disponiveis as $conquista) {
        $conquistada = isset($conquistadas[$conquista['id']]);
        $progresso_atual = calcularProgressoConquista($conquista, $stats);
        $progresso_percentual = min(100, ($progresso_atual / $conquista['objetivo']) * 100);
        
        $resultado[] = [
            'id' => $conquista['id'],
            'titulo' => $conquista['titulo'],
            'descricao' => $conquista['descricao'],
            'icone' => $conquista['icone'],
            'conquistada' => $conquistada,
            'data_conquista' => $conquistadas[$conquista['id']] ?? null,
            'progresso' => $progresso_percentual,
            'atual' => $progresso_atual,
            'objetivo' => $conquista['objetivo']
        ];
        
        // Verificar se acabou de conquistar
        if (!$conquistada && $progresso_atual >= $conquista['objetivo']) {
            concederConquista($pdo, $usuario_id, $conquista['id']);
            $resultado[count($resultado) - 1]['conquistada'] = true;
            $resultado[count($resultado) - 1]['data_conquista'] = date('Y-m-d H:i:s');
        }
    }
    
    return $resultado;
}

function buscarEstatisticasConquistas($pdo, $usuario_id) {
    $stmt = $pdo->prepare("
        SELECT 
            COUNT(CASE WHEN l.status = 'Lido' THEN 1 END) as livros_lidos,
            COUNT(DISTINCT c.id) as categorias_diferentes,
            COUNT(av.id) as avaliacoes_feitas,
            COALESCE(SUM(CASE WHEN l.status = 'Lido' THEN li.numero_paginas END), 0) as total_paginas,
            MIN(CASE 
                WHEN l.status = 'Lido' AND l.data_inicio IS NOT NULL AND l.data_fim IS NOT NULL
                THEN EXTRACT(EPOCH FROM (l.data_fim - l.data_inicio)) / 86400
            END) as menor_tempo_leitura
        FROM leituras l
        INNER JOIN livros li ON l.livro_id = li.id
        LEFT JOIN categorias c ON li.categoria_id = c.id
        LEFT JOIN avaliacoes av ON l.livro_id = av.livro_id AND l.usuario_id = av.usuario_id
        WHERE l.usuario_id = ?
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetch();
}

function calcularProgressoConquista($conquista, $stats) {
    switch ($conquista['id']) {
        case 'primeiro_livro':
        case 'bibliofilo':
        case 'devorador_de_livros':
            return $stats['livros_lidos'];
            
        case 'explorador_categorias':
            return $stats['categorias_diferentes'];
            
        case 'critico_ativo':
            return $stats['avaliacoes_feitas'];
            
        case 'leitor_rapido':
            return $stats['menor_tempo_leitura'] ? min($stats['menor_tempo_leitura'], $conquista['objetivo']) : 0;
            
        case 'maratonista':
            return $stats['total_paginas'];
            
        default:
            return 0;
    }
}

function concederConquista($pdo, $usuario_id, $conquista_id) {
    try {
        $stmt = $pdo->prepare("
            INSERT INTO conquistas_usuario (usuario_id, conquista_id, data_conquista)
            VALUES (?, ?, CURRENT_TIMESTAMP)
            ON CONFLICT (usuario_id, conquista_id) DO NOTHING
        ");
        
        return $stmt->execute([$usuario_id, $conquista_id]);
        
    } catch (PDOException $e) {
        error_log("Erro ao conceder conquista: " . $e->getMessage());
        return false;
    }
}
?>
```

## 🏆 4. Comparação com Outros Usuários

### Ranking e Estatísticas Comparativas
```php
<?php
function compararComOutrosUsuarios($pdo, $usuario_id, $where_periodo) {
    // Calcular estatísticas do usuário
    $stmt = $pdo->prepare("
        SELECT COUNT(CASE WHEN l.status = 'Lido' $where_periodo THEN 1 END) as meus_livros
        FROM leituras l
        WHERE l.usuario_id = ?
    ");
    $stmt->execute([$usuario_id]);
    $meus_dados = $stmt->fetch();
    
    // Buscar ranking de todos os usuários
    $stmt = $pdo->prepare("
        SELECT 
            u.id,
            u.nome,
            COUNT(CASE WHEN l.status = 'Lido' $where_periodo THEN 1 END) as livros_lidos,
            RANK() OVER (ORDER BY COUNT(CASE WHEN l.status = 'Lido' $where_periodo THEN 1 END) DESC) as ranking
        FROM usuarios u
        LEFT JOIN leituras l ON u.id = l.usuario_id
        WHERE u.ativo = true
        GROUP BY u.id, u.nome
        ORDER BY livros_lidos DESC
    ");
    
    $stmt->execute();
    $todos_usuarios = $stmt->fetchAll();
    
    $total_usuarios = count($todos_usuarios);
    $minha_posicao = 0;
    $usuarios_abaixo = 0;
    
    foreach ($todos_usuarios as $index => $usuario) {
        if ($usuario['id'] === $usuario_id) {
            $minha_posicao = $index + 1;
            $usuarios_abaixo = $total_usuarios - $minha_posicao;
            break;
        }
    }
    
    // Calcular média da comunidade
    $media_comunidade = $total_usuarios > 0 
        ? round(array_sum(array_column($todos_usuarios, 'livros_lidos')) / $total_usuarios, 1) 
        : 0;
    
    // Calcular percentil
    $percentil = $total_usuarios > 0 ? round(($usuarios_abaixo / $total_usuarios) * 100, 1) : 0;
    
    return [
        'ranking_livros' => $minha_posicao,
        'total_usuarios' => $total_usuarios,
        'percentil' => $percentil,
        'media_comunidade' => $media_comunidade,
        'meus_livros' => $meus_dados['meus_livros']
    ];
}
?>
```

## 📅 5. Relatórios Exportáveis

### Geração de Relatórios em PDF
```php
<?php
// Usando biblioteca TCPDF ou similar
function gerarRelatorioPDF($pdo, $usuario_id, $periodo = 'ano') {
    require_once('tcpdf/tcpdf.php');
    
    $dashboard = buscarDadosDashboard($pdo, $usuario_id, $periodo);
    $usuario = buscarDadosUsuario($pdo, $usuario_id);
    
    $pdf = new TCPDF(PDF_PAGE_ORIENTATION, PDF_UNIT, PDF_PAGE_FORMAT, true, 'UTF-8', false);
    
    $pdf->SetCreator('Sistema de Gerenciamento de Livros');
    $pdf->SetAuthor($usuario['nome']);
    $pdf->SetTitle('Relatório de Leituras - ' . $periodo);
    
    $pdf->AddPage();
    
    // Cabeçalho
    $pdf->SetFont('helvetica', 'B', 20);
    $pdf->Cell(0, 15, 'Relatório de Leituras', 0, 1, 'C');
    
    $pdf->SetFont('helvetica', '', 12);
    $pdf->Cell(0, 10, 'Usuário: ' . $usuario['nome'], 0, 1, 'L');
    $pdf->Cell(0, 10, 'Período: ' . ucfirst($periodo), 0, 1, 'L');
    $pdf->Cell(0, 10, 'Gerado em: ' . date('d/m/Y H:i'), 0, 1, 'L');
    
    $pdf->Ln(10);
    
    // Estatísticas principais
    $pdf->SetFont('helvetica', 'B', 14);
    $pdf->Cell(0, 10, 'Estatísticas Principais', 0, 1, 'L');
    
    $pdf->SetFont('helvetica', '', 11);
    $stats = $dashboard['stats_gerais'];
    
    $pdf->Cell(0, 8, '📚 Livros lidos: ' . $stats['livros_lidos'], 0, 1, 'L');
    $pdf->Cell(0, 8, '📄 Páginas lidas: ' . number_format($stats['total_paginas_lidas']), 0, 1, 'L');
    $pdf->Cell(0, 8, '⏱️ Tempo médio por livro: ' . $stats['media_dias_leitura'] . ' dias', 0, 1, 'L');
    $pdf->Cell(0, 8, '🌟 Categorias exploradas: ' . $stats['categorias_exploradas'], 0, 1, 'L');
    
    // Categorias favoritas
    if (!empty($dashboard['categorias_favoritas'])) {
        $pdf->Ln(10);
        $pdf->SetFont('helvetica', 'B', 14);
        $pdf->Cell(0, 10, 'Categorias Favoritas', 0, 1, 'L');
        
        $pdf->SetFont('helvetica', '', 11);
        foreach (array_slice($dashboard['categorias_favoritas'], 0, 5) as $categoria) {
            $pdf->Cell(0, 8, '• ' . $categoria['nome'] . ' (' . $categoria['total_livros'] . ' livros)', 0, 1, 'L');
        }
    }
    
    // Output PDF
    $filename = 'relatorio_leitura_' . $usuario_id . '_' . $periodo . '_' . date('Y-m-d') . '.pdf';
    $pdf->Output($filename, 'D');
}
?>
```

## 🚀 Próximos Passos

Após implementar o dashboard de estatísticas:
1. Configure o [Tutorial 8: Sistema de Favoritos](08-sistema-favoritos.md)
2. Desenvolva o [Tutorial 10: Sistema de Recomendações](10-sistema-recomendacoes.md)
3. Adicione notificações e alertas personalizados

---

💡 **Dica**: Use os insights do dashboard para motivar os usuários e sugerir novas leituras baseadas em seus hábitos e preferências.