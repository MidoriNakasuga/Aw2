# 🔍 Tutorial 9: Busca e Filtragem Avançada

Este tutorial explica como implementar um sistema completo de busca e filtragem, permitindo que usuários encontrem livros através de múltiplos critérios e filtros avançados.

## 🎯 O que você vai aprender

- Implementar busca textual inteligente
- Criar filtros por categoria, autor, editora e tags
- Filtrar por faixa de preço e número de páginas
- Ordenação por múltiplos critérios
- Busca por avaliação e popularidade
- Sistema de filtros salvos e histórico
- Otimização de performance para grandes volumes

## 📋 Pré-requisitos

- Banco de dados com livros, autores, categorias cadastrados
- Views `view_livros_completos` configurada
- Índices de busca instalados (incluindo pg_trgm para busca textual)

## 🗂️ 1. Estrutura da Função de Busca Principal

### Função PHP Master para Busca
```php
<?php
function buscarLivrosAvancado($pdo, $parametros = []) {
    try {
        // Parâmetros padrão
        $filtros = array_merge([
            'termo' => '',
            'categoria_id' => null,
            'autor_id' => null,
            'editora_id' => null,
            'tags' => [],
            'nota_minima' => null,
            'preco_min' => null,
            'preco_max' => null,
            'paginas_min' => null,
            'paginas_max' => null,
            'ano_inicio' => null,
            'ano_fim' => null,
            'idioma' => null,
            'ordenar_por' => 'relevancia',
            'ordem' => 'desc',
            'limit' => 20,
            'offset' => 0
        ], $parametros);
        
        // Construir query base
        $select = "
            SELECT DISTINCT
                l.id,
                l.titulo,
                l.subtitulo,
                l.capa_url,
                l.data_publicacao,
                l.numero_paginas,
                l.preco,
                l.idioma,
                c.nome as categoria_nome,
                c.cor as categoria_cor,
                e.nome as editora_nome,
                STRING_AGG(DISTINCT a.nome, ', ') as autores,
                STRING_AGG(DISTINCT t.nome, ', ') as tags,
                -- Estatísticas
                COALESCE(stats.media_avaliacoes, 0) as media_avaliacoes,
                COALESCE(stats.total_avaliacoes, 0) as total_avaliacoes,
                COALESCE(stats.total_leituras, 0) as total_leituras
        ";
        
        $from = "
            FROM livros l
            LEFT JOIN categorias c ON l.categoria_id = c.id
            LEFT JOIN editoras e ON l.editora_id = e.id
            LEFT JOIN livros_autores la ON l.id = la.livro_id
            LEFT JOIN autores a ON la.autor_id = a.id
            LEFT JOIN livros_tags lt ON l.id = lt.livro_id
            LEFT JOIN tags t ON lt.tag_id = t.id
            LEFT JOIN (
                SELECT 
                    livro_id,
                    ROUND(AVG(nota), 2) as media_avaliacoes,
                    COUNT(id) as total_avaliacoes,
                    (SELECT COUNT(*) FROM leituras WHERE livro_id = av.livro_id) as total_leituras
                FROM avaliacoes av
                GROUP BY livro_id
            ) stats ON l.id = stats.livro_id
        ";
        
        // Construir condições WHERE
        $where_conditions = ['l.ativo = true'];
        $params = [];
        
        // Busca textual
        if (!empty($filtros['termo'])) {
            $termo = trim($filtros['termo']);
            $where_conditions[] = "(
                l.titulo ILIKE ? OR 
                l.subtitulo ILIKE ? OR 
                l.descricao ILIKE ? OR
                a.nome ILIKE ? OR
                similarity(l.titulo, ?) > 0.3
            )";
            $termo_like = "%$termo%";
            $params = array_merge($params, [$termo_like, $termo_like, $termo_like, $termo_like, $termo]);
        }
        
        // Filtro por categoria
        if (!empty($filtros['categoria_id'])) {
            $where_conditions[] = "l.categoria_id = ?";
            $params[] = $filtros['categoria_id'];
        }
        
        // Filtro por autor
        if (!empty($filtros['autor_id'])) {
            $where_conditions[] = "EXISTS (
                SELECT 1 FROM livros_autores la2 
                WHERE la2.livro_id = l.id AND la2.autor_id = ?
            )";
            $params[] = $filtros['autor_id'];
        }
        
        // Filtro por editora
        if (!empty($filtros['editora_id'])) {
            $where_conditions[] = "l.editora_id = ?";
            $params[] = $filtros['editora_id'];
        }
        
        // Filtro por tags
        if (!empty($filtros['tags']) && is_array($filtros['tags'])) {
            $placeholders = str_repeat('?,', count($filtros['tags']) - 1) . '?';
            $where_conditions[] = "EXISTS (
                SELECT 1 FROM livros_tags lt2 
                INNER JOIN tags t2 ON lt2.tag_id = t2.id
                WHERE lt2.livro_id = l.id AND t2.nome IN ($placeholders)
            )";
            $params = array_merge($params, $filtros['tags']);
        }
        
        // Filtros de preço
        if (is_numeric($filtros['preco_min'])) {
            $where_conditions[] = "l.preco >= ?";
            $params[] = $filtros['preco_min'];
        }
        
        if (is_numeric($filtros['preco_max'])) {
            $where_conditions[] = "l.preco <= ?";
            $params[] = $filtros['preco_max'];
        }
        
        // Filtros de número de páginas
        if (is_numeric($filtros['paginas_min'])) {
            $where_conditions[] = "l.numero_paginas >= ?";
            $params[] = $filtros['paginas_min'];
        }
        
        if (is_numeric($filtros['paginas_max'])) {
            $where_conditions[] = "l.numero_paginas <= ?";
            $params[] = $filtros['paginas_max'];
        }
        
        // Filtros de ano
        if (is_numeric($filtros['ano_inicio'])) {
            $where_conditions[] = "EXTRACT(YEAR FROM l.data_publicacao) >= ?";
            $params[] = $filtros['ano_inicio'];
        }
        
        if (is_numeric($filtros['ano_fim'])) {
            $where_conditions[] = "EXTRACT(YEAR FROM l.data_publicacao) <= ?";
            $params[] = $filtros['ano_fim'];
        }
        
        // Filtro por idioma
        if (!empty($filtros['idioma'])) {
            $where_conditions[] = "l.idioma = ?";
            $params[] = $filtros['idioma'];
        }
        
        // Construir WHERE completo
        $where = empty($where_conditions) ? "" : "WHERE " . implode(" AND ", $where_conditions);
        
        // GROUP BY
        $group_by = "
            GROUP BY l.id, l.titulo, l.subtitulo, l.capa_url, l.data_publicacao, 
                     l.numero_paginas, l.preco, l.idioma, c.nome, c.cor, e.nome,
                     stats.media_avaliacoes, stats.total_avaliacoes, stats.total_leituras
        ";
        
        // HAVING para filtros que dependem de agregação
        $having_conditions = [];
        
        if (is_numeric($filtros['nota_minima'])) {
            $having_conditions[] = "COALESCE(stats.media_avaliacoes, 0) >= ?";
            $params[] = $filtros['nota_minima'];
        }
        
        $having = empty($having_conditions) ? "" : "HAVING " . implode(" AND ", $having_conditions);
        
        // ORDER BY
        $order_by = construirOrdenacao($filtros['ordenar_por'], $filtros['ordem'], !empty($filtros['termo']));
        
        // LIMIT e OFFSET
        $limit = "LIMIT ? OFFSET ?";
        $params[] = $filtros['limit'];
        $params[] = $filtros['offset'];
        
        // Query final
        $query = "$select $from $where $group_by $having $order_by $limit";
        
        $stmt = $pdo->prepare($query);
        $stmt->execute($params);
        $resultados = $stmt->fetchAll();
        
        // Contar total de resultados (sem limit)
        $count_query = "
            SELECT COUNT(DISTINCT l.id) 
            $from $where 
            " . (!empty($having_conditions) ? "AND " . str_replace("HAVING ", "", $having) : "");
        
        $count_params = array_slice($params, 0, -2); // Remove limit e offset
        $stmt_count = $pdo->prepare($count_query);
        $stmt_count->execute($count_params);
        $total_resultados = $stmt_count->fetchColumn();
        
        return [
            'sucesso' => true,
            'resultados' => $resultados,
            'total' => $total_resultados,
            'pagina_atual' => floor($filtros['offset'] / $filtros['limit']) + 1,
            'total_paginas' => ceil($total_resultados / $filtros['limit']),
            'filtros_aplicados' => $filtros
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro na busca: ' . $e->getMessage()];
    }
}

function construirOrdenacao($ordenar_por, $ordem, $tem_busca_textual) {
    $ordem = strtolower($ordem) === 'desc' ? 'DESC' : 'ASC';
    
    switch ($ordenar_por) {
        case 'titulo':
            return "ORDER BY l.titulo $ordem";
            
        case 'data_publicacao':
            return "ORDER BY l.data_publicacao $ordem NULLS LAST, l.titulo ASC";
            
        case 'preco':
            return "ORDER BY l.preco $ordem NULLS LAST, l.titulo ASC";
            
        case 'paginas':
            return "ORDER BY l.numero_paginas $ordem NULLS LAST, l.titulo ASC";
            
        case 'avaliacao':
            return "ORDER BY stats.media_avaliacoes $ordem NULLS LAST, stats.total_avaliacoes DESC, l.titulo ASC";
            
        case 'popularidade':
            return "ORDER BY stats.total_leituras $ordem NULLS LAST, stats.total_avaliacoes DESC, l.titulo ASC";
            
        case 'relevancia':
        default:
            if ($tem_busca_textual) {
                return "ORDER BY 
                    similarity(l.titulo, ?) DESC,
                    stats.media_avaliacoes DESC NULLS LAST,
                    stats.total_avaliacoes DESC NULLS LAST,
                    l.titulo ASC";
            } else {
                return "ORDER BY 
                    stats.media_avaliacoes DESC NULLS LAST,
                    stats.total_avaliacoes DESC NULLS LAST,
                    l.data_publicacao DESC NULLS LAST,
                    l.titulo ASC";
            }
    }
}
?>
```

## 🎨 2. Interface de Busca Avançada

### Formulário HTML com Filtros
```html
<!-- busca_livros.php -->
<div class="busca-avancada">
    <form method="GET" action="buscar.php" id="form-busca">
        <!-- Busca Principal -->
        <div class="busca-principal">
            <div class="input-busca">
                <input type="text" 
                       name="termo" 
                       id="termo-busca"
                       value="<?= htmlspecialchars($_GET['termo'] ?? '') ?>"
                       placeholder="Digite o título, autor ou palavra-chave..."
                       autocomplete="off">
                <button type="submit" class="btn-buscar">
                    🔍 Buscar
                </button>
            </div>
            
            <!-- Sugestões de busca -->
            <div id="sugestoes-busca" class="sugestoes-container"></div>
        </div>
        
        <!-- Filtros Expandíveis -->
        <div class="filtros-container">
            <button type="button" class="toggle-filtros" onclick="toggleFiltros()">
                <span id="filtros-texto">Mostrar Filtros</span> 
                <span id="filtros-icone">▼</span>
            </button>
            
            <div class="filtros-avancados" id="filtros-avancados" style="display: none;">
                <div class="filtros-grid">
                    <!-- Categoria -->
                    <div class="filtro-grupo">
                        <label for="categoria_id">Categoria:</label>
                        <select name="categoria_id" id="categoria_id">
                            <option value="">Todas as categorias</option>
                            <?php
                            $stmt = $pdo->query("
                                SELECT c.id, c.nome, COUNT(l.id) as total_livros
                                FROM categorias c
                                LEFT JOIN livros l ON c.id = l.categoria_id AND l.ativo = true
                                GROUP BY c.id, c.nome
                                HAVING COUNT(l.id) > 0
                                ORDER BY c.nome
                            ");
                            while ($categoria = $stmt->fetch()) {
                                $selected = ($_GET['categoria_id'] ?? '') == $categoria['id'] ? 'selected' : '';
                                echo "<option value='{$categoria['id']}' $selected>
                                        {$categoria['nome']} ({$categoria['total_livros']})
                                      </option>";
                            }
                            ?>
                        </select>
                    </div>
                    
                    <!-- Autor -->
                    <div class="filtro-grupo">
                        <label for="autor_id">Autor:</label>
                        <select name="autor_id" id="autor_id">
                            <option value="">Todos os autores</option>
                            <?php
                            $stmt = $pdo->query("
                                SELECT a.id, a.nome, COUNT(DISTINCT la.livro_id) as total_livros
                                FROM autores a
                                INNER JOIN livros_autores la ON a.id = la.autor_id
                                INNER JOIN livros l ON la.livro_id = l.id AND l.ativo = true
                                GROUP BY a.id, a.nome
                                ORDER BY total_livros DESC, a.nome
                                LIMIT 50
                            ");
                            while ($autor = $stmt->fetch()) {
                                $selected = ($_GET['autor_id'] ?? '') == $autor['id'] ? 'selected' : '';
                                echo "<option value='{$autor['id']}' $selected>
                                        {$autor['nome']} ({$autor['total_livros']})
                                      </option>";
                            }
                            ?>
                        </select>
                    </div>
                    
                    <!-- Editora -->
                    <div class="filtro-grupo">
                        <label for="editora_id">Editora:</label>
                        <select name="editora_id" id="editora_id">
                            <option value="">Todas as editoras</option>
                            <?php
                            $stmt = $pdo->query("
                                SELECT e.id, e.nome, COUNT(l.id) as total_livros
                                FROM editoras e
                                INNER JOIN livros l ON e.id = l.editora_id AND l.ativo = true
                                GROUP BY e.id, e.nome
                                ORDER BY total_livros DESC, e.nome
                                LIMIT 30
                            ");
                            while ($editora = $stmt->fetch()) {
                                $selected = ($_GET['editora_id'] ?? '') == $editora['id'] ? 'selected' : '';
                                echo "<option value='{$editora['id']}' $selected>
                                        {$editora['nome']} ({$editora['total_livros']})
                                      </option>";
                            }
                            ?>
                        </select>
                    </div>
                    
                    <!-- Avaliação Mínima -->
                    <div class="filtro-grupo">
                        <label for="nota_minima">Avaliação mínima:</label>
                        <div class="rating-filter">
                            <select name="nota_minima" id="nota_minima">
                                <option value="">Qualquer nota</option>
                                <option value="4" <?= ($_GET['nota_minima'] ?? '') == '4' ? 'selected' : '' ?>>4+ ⭐</option>
                                <option value="3" <?= ($_GET['nota_minima'] ?? '') == '3' ? 'selected' : '' ?>>3+ ⭐</option>
                                <option value="2" <?= ($_GET['nota_minima'] ?? '') == '2' ? 'selected' : '' ?>>2+ ⭐</option>
                                <option value="1" <?= ($_GET['nota_minima'] ?? '') == '1' ? 'selected' : '' ?>>1+ ⭐</option>
                            </select>
                        </div>
                    </div>
                    
                    <!-- Faixa de Preço -->
                    <div class="filtro-grupo filtro-duplo">
                        <label>Faixa de preço (R$):</label>
                        <div class="range-inputs">
                            <input type="number" 
                                   name="preco_min" 
                                   placeholder="Mín" 
                                   value="<?= htmlspecialchars($_GET['preco_min'] ?? '') ?>"
                                   min="0" 
                                   step="0.01">
                            <span>até</span>
                            <input type="number" 
                                   name="preco_max" 
                                   placeholder="Máx" 
                                   value="<?= htmlspecialchars($_GET['preco_max'] ?? '') ?>"
                                   min="0" 
                                   step="0.01">
                        </div>
                    </div>
                    
                    <!-- Número de Páginas -->
                    <div class="filtro-grupo filtro-duplo">
                        <label>Número de páginas:</label>
                        <div class="range-inputs">
                            <input type="number" 
                                   name="paginas_min" 
                                   placeholder="Mín" 
                                   value="<?= htmlspecialchars($_GET['paginas_min'] ?? '') ?>"
                                   min="1">
                            <span>até</span>
                            <input type="number" 
                                   name="paginas_max" 
                                   placeholder="Máx" 
                                   value="<?= htmlspecialchars($_GET['paginas_max'] ?? '') ?>"
                                   min="1">
                        </div>
                    </div>
                    
                    <!-- Ano de Publicação -->
                    <div class="filtro-grupo filtro-duplo">
                        <label>Ano de publicação:</label>
                        <div class="range-inputs">
                            <input type="number" 
                                   name="ano_inicio" 
                                   placeholder="De" 
                                   value="<?= htmlspecialchars($_GET['ano_inicio'] ?? '') ?>"
                                   min="1000" 
                                   max="<?= date('Y') ?>">
                            <span>até</span>
                            <input type="number" 
                                   name="ano_fim" 
                                   placeholder="Até" 
                                   value="<?= htmlspecialchars($_GET['ano_fim'] ?? '') ?>"
                                   min="1000" 
                                   max="<?= date('Y') ?>">
                        </div>
                    </div>
                    
                    <!-- Idioma -->
                    <div class="filtro-grupo">
                        <label for="idioma">Idioma:</label>
                        <select name="idioma" id="idioma">
                            <option value="">Todos os idiomas</option>
                            <?php
                            $stmt = $pdo->query("
                                SELECT idioma, COUNT(*) as total
                                FROM livros 
                                WHERE ativo = true AND idioma IS NOT NULL
                                GROUP BY idioma
                                ORDER BY total DESC
                            ");
                            while ($idioma = $stmt->fetch()) {
                                $selected = ($_GET['idioma'] ?? '') == $idioma['idioma'] ? 'selected' : '';
                                echo "<option value='{$idioma['idioma']}' $selected>
                                        {$idioma['idioma']} ({$idioma['total']})
                                      </option>";
                            }
                            ?>
                        </select>
                    </div>
                    
                    <!-- Tags -->
                    <div class="filtro-grupo filtro-tags">
                        <label for="tags-input">Tags:</label>
                        <div class="tags-container">
                            <input type="text" 
                                   id="tags-input" 
                                   placeholder="Digite uma tag..."
                                   autocomplete="off">
                            <div class="tags-selecionadas" id="tags-selecionadas">
                                <?php 
                                if (!empty($_GET['tags'])) {
                                    foreach (explode(',', $_GET['tags']) as $tag) {
                                        $tag = trim($tag);
                                        if ($tag) {
                                            echo "<span class='tag-item'>
                                                    $tag 
                                                    <button type='button' onclick='removerTag(\"$tag\")'>×</button>
                                                    <input type='hidden' name='tags[]' value='$tag'>
                                                  </span>";
                                        }
                                    }
                                }
                                ?>
                            </div>
                            <div class="tags-sugeridas" id="tags-sugeridas"></div>
                        </div>
                    </div>
                </div>
                
                <!-- Ações dos Filtros -->
                <div class="filtros-acoes">
                    <button type="submit" class="btn-aplicar">Aplicar Filtros</button>
                    <button type="button" class="btn-limpar" onclick="limparFiltros()">Limpar Filtros</button>
                    <button type="button" class="btn-salvar" onclick="salvarFiltros()">Salvar Busca</button>
                </div>
            </div>
        </div>
    </form>
    
    <!-- Ordenação e Visualização -->
    <div class="resultados-controles">
        <div class="ordenacao">
            <label for="ordenar">Ordenar por:</label>
            <select name="ordenar_por" id="ordenar" onchange="alterarOrdenacao()">
                <option value="relevancia" <?= ($_GET['ordenar_por'] ?? 'relevancia') == 'relevancia' ? 'selected' : '' ?>>Relevância</option>
                <option value="titulo" <?= ($_GET['ordenar_por'] ?? '') == 'titulo' ? 'selected' : '' ?>>Título</option>
                <option value="data_publicacao" <?= ($_GET['ordenar_por'] ?? '') == 'data_publicacao' ? 'selected' : '' ?>>Data de Publicação</option>
                <option value="avaliacao" <?= ($_GET['ordenar_por'] ?? '') == 'avaliacao' ? 'selected' : '' ?>>Melhor Avaliação</option>
                <option value="popularidade" <?= ($_GET['ordenar_por'] ?? '') == 'popularidade' ? 'selected' : '' ?>>Mais Popular</option>
                <option value="preco" <?= ($_GET['ordenar_por'] ?? '') == 'preco' ? 'selected' : '' ?>>Preço</option>
            </select>
            
            <select name="ordem" id="ordem" onchange="alterarOrdenacao()">
                <option value="desc" <?= ($_GET['ordem'] ?? 'desc') == 'desc' ? 'selected' : '' ?>>Decrescente</option>
                <option value="asc" <?= ($_GET['ordem'] ?? '') == 'asc' ? 'selected' : '' ?>>Crescente</option>
            </select>
        </div>
        
        <div class="resultados-por-pagina">
            <label for="limit">Resultados por página:</label>
            <select name="limit" id="limit" onchange="alterarLimitePagina()">
                <option value="10" <?= ($_GET['limit'] ?? '20') == '10' ? 'selected' : '' ?>>10</option>
                <option value="20" <?= ($_GET['limit'] ?? '20') == '20' ? 'selected' : '' ?>>20</option>
                <option value="50" <?= ($_GET['limit'] ?? '20') == '50' ? 'selected' : '' ?>>50</option>
                <option value="100" <?= ($_GET['limit'] ?? '20') == '100' ? 'selected' : '' ?>>100</option>
            </select>
        </div>
        
        <div class="modo-visualizacao">
            <button type="button" class="btn-view" data-view="grid" onclick="alterarVisualizacao('grid')">⊞</button>
            <button type="button" class="btn-view active" data-view="list" onclick="alterarVisualizacao('list')">☰</button>
        </div>
    </div>
</div>

<style>
.busca-avancada {
    background: white;
    padding: 20px;
    border-radius: 8px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    margin-bottom: 20px;
}

.busca-principal {
    margin-bottom: 20px;
    position: relative;
}

.input-busca {
    display: flex;
    gap: 10px;
}

.input-busca input[type="text"] {
    flex: 1;
    padding: 12px;
    border: 2px solid #ddd;
    border-radius: 6px;
    font-size: 1em;
}

.input-busca input[type="text"]:focus {
    outline: none;
    border-color: #007bff;
    box-shadow: 0 0 0 3px rgba(0, 123, 255, 0.25);
}

.btn-buscar {
    background: #007bff;
    color: white;
    border: none;
    padding: 12px 24px;
    border-radius: 6px;
    cursor: pointer;
    font-weight: 500;
    transition: background 0.3s;
}

.btn-buscar:hover {
    background: #0056b3;
}

.sugestoes-container {
    position: absolute;
    top: 100%;
    left: 0;
    right: 80px;
    background: white;
    border: 1px solid #ddd;
    border-top: none;
    border-radius: 0 0 6px 6px;
    max-height: 200px;
    overflow-y: auto;
    z-index: 100;
    display: none;
}

.toggle-filtros {
    background: #f8f9fa;
    border: 1px solid #dee2e6;
    padding: 10px 20px;
    border-radius: 6px;
    cursor: pointer;
    width: 100%;
    text-align: left;
    display: flex;
    justify-content: space-between;
    align-items: center;
}

.toggle-filtros:hover {
    background: #e9ecef;
}

.filtros-avancados {
    border: 1px solid #dee2e6;
    border-top: none;
    padding: 20px;
    background: #f8f9fa;
}

.filtros-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
    gap: 20px;
    margin-bottom: 20px;
}

.filtro-grupo {
    display: flex;
    flex-direction: column;
    gap: 8px;
}

.filtro-duplo .range-inputs {
    display: flex;
    align-items: center;
    gap: 10px;
}

.filtro-duplo .range-inputs input {
    flex: 1;
    min-width: 80px;
}

.filtro-duplo .range-inputs span {
    color: #6c757d;
    font-size: 0.9em;
}

.tags-container {
    position: relative;
}

.tags-selecionadas {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
    margin: 10px 0;
}

.tag-item {
    background: #007bff;
    color: white;
    padding: 4px 8px;
    border-radius: 12px;
    font-size: 0.9em;
    display: flex;
    align-items: center;
    gap: 4px;
}

.tag-item button {
    background: none;
    border: none;
    color: white;
    cursor: pointer;
    font-size: 1.2em;
    line-height: 1;
}

.filtros-acoes {
    display: flex;
    gap: 10px;
    justify-content: center;
    padding-top: 20px;
    border-top: 1px solid #dee2e6;
}

.resultados-controles {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 15px 0;
    border-bottom: 1px solid #dee2e6;
    margin-bottom: 20px;
}

.ordenacao, .resultados-por-pagina {
    display: flex;
    align-items: center;
    gap: 10px;
}

.modo-visualizacao {
    display: flex;
    gap: 5px;
}

.btn-view {
    padding: 8px 12px;
    border: 1px solid #dee2e6;
    background: white;
    cursor: pointer;
    border-radius: 4px;
}

.btn-view.active {
    background: #007bff;
    color: white;
    border-color: #007bff;
}

@media (max-width: 768px) {
    .filtros-grid {
        grid-template-columns: 1fr;
    }
    
    .resultados-controles {
        flex-direction: column;
        gap: 15px;
        align-items: stretch;
    }
    
    .ordenacao, .resultados-por-pagina, .modo-visualizacao {
        justify-content: center;
    }
}
</style>

<script>
let filtrosAbertos = false;

function toggleFiltros() {
    const filtros = document.getElementById('filtros-avancados');
    const texto = document.getElementById('filtros-texto');
    const icone = document.getElementById('filtros-icone');
    
    filtrosAbertos = !filtrosAbertos;
    
    if (filtrosAbertos) {
        filtros.style.display = 'block';
        texto.textContent = 'Ocultar Filtros';
        icone.textContent = '▲';
    } else {
        filtros.style.display = 'none';
        texto.textContent = 'Mostrar Filtros';
        icone.textContent = '▼';
    }
}

function limparFiltros() {
    // Limpar todos os campos do formulário exceto o termo de busca
    const form = document.getElementById('form-busca');
    const inputs = form.querySelectorAll('select, input[type="number"]');
    
    inputs.forEach(input => {
        if (input.name !== 'termo') {
            input.value = '';
        }
    });
    
    // Limpar tags
    document.getElementById('tags-selecionadas').innerHTML = '';
    
    // Submeter formulário
    form.submit();
}

function alterarOrdenacao() {
    document.getElementById('form-busca').submit();
}

function alterarLimitePagina() {
    document.getElementById('form-busca').submit();
}

function alterarVisualizacao(modo) {
    const botoes = document.querySelectorAll('.btn-view');
    botoes.forEach(btn => btn.classList.remove('active'));
    document.querySelector(`[data-view="${modo}"]`).classList.add('active');
    
    // Aplicar classe ao container de resultados
    const container = document.querySelector('.resultados-lista');
    if (container) {
        container.className = `resultados-lista view-${modo}`;
    }
    
    // Salvar preferência no localStorage
    localStorage.setItem('visualizacao-preferida', modo);
}

// Sugestões de busca em tempo real
let timeoutBusca;
document.getElementById('termo-busca').addEventListener('input', function() {
    clearTimeout(timeoutBusca);
    const termo = this.value.trim();
    
    if (termo.length >= 2) {
        timeoutBusca = setTimeout(() => {
            buscarSugestoes(termo);
        }, 300);
    } else {
        document.getElementById('sugestoes-busca').style.display = 'none';
    }
});

function buscarSugestoes(termo) {
    fetch(`sugestoes_busca.php?termo=${encodeURIComponent(termo)}`)
        .then(response => response.json())
        .then(data => {
            const container = document.getElementById('sugestoes-busca');
            
            if (data.sugestoes && data.sugestoes.length > 0) {
                container.innerHTML = data.sugestoes.map(item => 
                    `<div class="sugestao-item" onclick="selecionarSugestao('${item.titulo}')">
                        <strong>${item.titulo}</strong>
                        <small>${item.autores || ''}</small>
                    </div>`
                ).join('');
                container.style.display = 'block';
            } else {
                container.style.display = 'none';
            }
        })
        .catch(error => {
            console.error('Erro ao buscar sugestões:', error);
        });
}

function selecionarSugestao(titulo) {
    document.getElementById('termo-busca').value = titulo;
    document.getElementById('sugestoes-busca').style.display = 'none';
    document.getElementById('form-busca').submit();
}

// Fechar sugestões quando clicar fora
document.addEventListener('click', function(e) {
    if (!e.target.closest('.busca-principal')) {
        document.getElementById('sugestoes-busca').style.display = 'none';
    }
});

// Sistema de tags
function adicionarTag(nome) {
    const container = document.getElementById('tags-selecionadas');
    const tagElement = document.createElement('span');
    tagElement.className = 'tag-item';
    tagElement.innerHTML = `
        ${nome} 
        <button type="button" onclick="removerTag('${nome}')">×</button>
        <input type="hidden" name="tags[]" value="${nome}">
    `;
    container.appendChild(tagElement);
}

function removerTag(nome) {
    const tags = document.querySelectorAll('.tag-item');
    tags.forEach(tag => {
        if (tag.textContent.trim().startsWith(nome)) {
            tag.remove();
        }
    });
}

// Carregar preferência de visualização
document.addEventListener('DOMContentLoaded', function() {
    const visualizacaoPreferida = localStorage.getItem('visualizacao-preferida') || 'list';
    alterarVisualizacao(visualizacaoPreferida);
});
</script>
```

## 📊 3. Exibição dos Resultados

### Template para Lista de Resultados
```php
<?php
// Executar busca
$parametros_busca = [
    'termo' => $_GET['termo'] ?? '',
    'categoria_id' => $_GET['categoria_id'] ?? null,
    'autor_id' => $_GET['autor_id'] ?? null,
    'editora_id' => $_GET['editora_id'] ?? null,
    'tags' => $_GET['tags'] ?? [],
    'nota_minima' => $_GET['nota_minima'] ?? null,
    'preco_min' => $_GET['preco_min'] ?? null,
    'preco_max' => $_GET['preco_max'] ?? null,
    'paginas_min' => $_GET['paginas_min'] ?? null,
    'paginas_max' => $_GET['paginas_max'] ?? null,
    'ano_inicio' => $_GET['ano_inicio'] ?? null,
    'ano_fim' => $_GET['ano_fim'] ?? null,
    'idioma' => $_GET['idioma'] ?? null,
    'ordenar_por' => $_GET['ordenar_por'] ?? 'relevancia',
    'ordem' => $_GET['ordem'] ?? 'desc',
    'limit' => intval($_GET['limit'] ?? 20),
    'offset' => intval($_GET['offset'] ?? 0)
];

$resultado_busca = buscarLivrosAvancado($pdo, $parametros_busca);
?>

<!-- resultados_busca.php -->
<?php if ($resultado_busca['sucesso']): ?>
<div class="resultados-info">
    <p>
        Encontrados <strong><?= number_format($resultado_busca['total']) ?></strong> resultados
        <?php if (!empty($parametros_busca['termo'])): ?>
        para <strong>"<?= htmlspecialchars($parametros_busca['termo']) ?>"</strong>
        <?php endif; ?>
        
        <?php if ($resultado_busca['total'] > $parametros_busca['limit']): ?>
        - Página <?= $resultado_busca['pagina_atual'] ?> de <?= $resultado_busca['total_paginas'] ?>
        <?php endif; ?>
    </p>
</div>

<!-- Filtros Ativos -->
<?php if (temFiltrosAtivos($parametros_busca)): ?>
<div class="filtros-ativos">
    <h4>Filtros aplicados:</h4>
    <div class="badges-filtros">
        <?php exibirFiltrosAtivos($pdo, $parametros_busca); ?>
        <button type="button" class="limpar-todos" onclick="limparTodosFiltros()">
            Limpar todos ×
        </button>
    </div>
</div>
<?php endif; ?>

<!-- Lista de Resultados -->
<div class="resultados-lista view-list">
    <?php foreach ($resultado_busca['resultados'] as $livro): ?>
    <div class="livro-item">
        <div class="livro-capa">
            <?php if ($livro['capa_url']): ?>
            <img src="<?= htmlspecialchars($livro['capa_url']) ?>" 
                 alt="Capa de <?= htmlspecialchars($livro['titulo']) ?>"
                 loading="lazy">
            <?php else: ?>
            <div class="capa-placeholder">
                <span>📚</span>
            </div>
            <?php endif; ?>
        </div>
        
        <div class="livro-detalhes">
            <h3 class="livro-titulo">
                <a href="detalhes_livro.php?id=<?= $livro['id'] ?>">
                    <?= htmlspecialchars($livro['titulo']) ?>
                </a>
            </h3>
            
            <?php if ($livro['subtitulo']): ?>
            <p class="livro-subtitulo"><?= htmlspecialchars($livro['subtitulo']) ?></p>
            <?php endif; ?>
            
            <div class="livro-meta">
                <?php if ($livro['autores']): ?>
                <span class="autores">
                    👤 <?= htmlspecialchars($livro['autores']) ?>
                </span>
                <?php endif; ?>
                
                <?php if ($livro['categoria_nome']): ?>
                <span class="categoria">
                    📂 <?= htmlspecialchars($livro['categoria_nome']) ?>
                </span>
                <?php endif; ?>
                
                <?php if ($livro['editora_nome']): ?>
                <span class="editora">
                    🏢 <?= htmlspecialchars($livro['editora_nome']) ?>
                </span>
                <?php endif; ?>
                
                <?php if ($livro['data_publicacao']): ?>
                <span class="ano">
                    📅 <?= date('Y', strtotime($livro['data_publicacao'])) ?>
                </span>
                <?php endif; ?>
                
                <?php if ($livro['numero_paginas']): ?>
                <span class="paginas">
                    📄 <?= number_format($livro['numero_paginas']) ?> páginas
                </span>
                <?php endif; ?>
                
                <?php if ($livro['idioma']): ?>
                <span class="idioma">
                    🌐 <?= htmlspecialchars($livro['idioma']) ?>
                </span>
                <?php endif; ?>
            </div>
            
            <div class="livro-estatisticas">
                <?php if ($livro['media_avaliacoes'] > 0): ?>
                <div class="avaliacao">
                    <div class="estrelas">
                        <?php for ($i = 1; $i <= 5; $i++): ?>
                        <span class="estrela <?= $i <= round($livro['media_avaliacoes']) ? 'ativa' : '' ?>">★</span>
                        <?php endfor; ?>
                    </div>
                    <span class="nota"><?= $livro['media_avaliacoes'] ?></span>
                    <span class="total">(<?= $livro['total_avaliacoes'] ?> avaliações)</span>
                </div>
                <?php endif; ?>
                
                <?php if ($livro['total_leituras'] > 0): ?>
                <div class="leituras">
                    📖 <?= $livro['total_leituras'] ?> leitores
                </div>
                <?php endif; ?>
                
                <?php if ($livro['preco'] > 0): ?>
                <div class="preco">
                    💰 R$ <?= number_format($livro['preco'], 2, ',', '.') ?>
                </div>
                <?php endif; ?>
            </div>
            
            <?php if ($livro['tags']): ?>
            <div class="livro-tags">
                <?php foreach (explode(', ', $livro['tags']) as $tag): ?>
                <span class="tag-badge"><?= htmlspecialchars(trim($tag)) ?></span>
                <?php endforeach; ?>
            </div>
            <?php endif; ?>
        </div>
        
        <div class="livro-acoes">
            <a href="detalhes_livro.php?id=<?= $livro['id'] ?>" class="btn-detalhes">
                Ver Detalhes
            </a>
            
            <?php if (isset($usuario_logado)): ?>
            <div class="acoes-rapidas">
                <button onclick="adicionarListaLeitura('<?= $livro['id'] ?>')" title="Adicionar à lista">
                    📚
                </button>
                <button onclick="adicionarFavoritos('<?= $livro['id'] ?>')" title="Adicionar aos favoritos">
                    ❤️
                </button>
                <button onclick="avaliarRapido('<?= $livro['id'] ?>')" title="Avaliar">
                    ⭐
                </button>
            </div>
            <?php endif; ?>
        </div>
    </div>
    <?php endforeach; ?>
</div>

<!-- Paginação -->
<?php if ($resultado_busca['total_paginas'] > 1): ?>
<div class="paginacao">
    <?= gerarPaginacao($resultado_busca['pagina_atual'], $resultado_busca['total_paginas'], $_GET) ?>
</div>
<?php endif; ?>

<?php else: ?>
<div class="erro-busca">
    <p>Erro na busca: <?= htmlspecialchars($resultado_busca['erro']) ?></p>
</div>
<?php endif; ?>

<!-- Se não há resultados -->
<?php if ($resultado_busca['sucesso'] && empty($resultado_busca['resultados'])): ?>
<div class="sem-resultados">
    <h3>Nenhum livro encontrado</h3>
    <p>Tente:</p>
    <ul>
        <li>Verificar a ortografia dos termos de busca</li>
        <li>Usar termos mais gerais</li>
        <li>Remover alguns filtros</li>
        <li>Buscar por autor ou categoria</li>
    </ul>
    
    <div class="sugestoes-alternativas">
        <h4>Que tal explorar:</h4>
        <?php
        $sugestoes = buscarLivrosPopulares($pdo, 6);
        foreach ($sugestoes as $sugestao):
        ?>
        <a href="detalhes_livro.php?id=<?= $sugestao['id'] ?>" class="sugestao-livro">
            <?= htmlspecialchars($sugestao['titulo']) ?>
        </a>
        <?php endforeach; ?>
    </div>
</div>
<?php endif; ?>
```

## 🎯 4. Funcionalidades Auxiliares

### Sugestões de Busca em Tempo Real
```php
<?php
// sugestoes_busca.php
function buscarSugestoes($pdo, $termo, $limite = 8) {
    $stmt = $pdo->prepare("
        SELECT DISTINCT
            l.id,
            l.titulo,
            STRING_AGG(DISTINCT a.nome, ', ') as autores,
            similarity(l.titulo, ?) as relevancia
        FROM livros l
        LEFT JOIN livros_autores la ON l.id = la.livro_id
        LEFT JOIN autores a ON la.autor_id = a.id
        WHERE l.ativo = true
          AND (l.titulo ILIKE ? OR similarity(l.titulo, ?) > 0.2)
        GROUP BY l.id, l.titulo, relevancia
        ORDER BY relevancia DESC, l.titulo
        LIMIT ?
    ");
    
    $termo_like = "%$termo%";
    $stmt->execute([$termo, $termo_like, $termo, $limite]);
    
    return $stmt->fetchAll();
}

if (isset($_GET['termo'])) {
    $termo = trim($_GET['termo']);
    $sugestoes = buscarSugestoes($pdo, $termo);
    
    header('Content-Type: application/json');
    echo json_encode(['sugestoes' => $sugestoes]);
    exit;
}
?>
```

### Filtros Salvos
```php
<?php
function salvarFiltrosBusca($pdo, $usuario_id, $nome_filtro, $parametros) {
    $stmt = $pdo->prepare("
        INSERT INTO filtros_salvos (usuario_id, nome, parametros)
        VALUES (?, ?, ?)
        ON CONFLICT (usuario_id, nome)
        DO UPDATE SET parametros = EXCLUDED.parametros, updated_at = CURRENT_TIMESTAMP
    ");
    
    return $stmt->execute([$usuario_id, $nome_filtro, json_encode($parametros)]);
}

function buscarFiltrosSalvos($pdo, $usuario_id) {
    $stmt = $pdo->prepare("
        SELECT id, nome, parametros, created_at
        FROM filtros_salvos
        WHERE usuario_id = ?
        ORDER BY updated_at DESC
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetchAll();
}
?>
```

## 🚀 Próximos Passos

Após implementar a busca avançada:
1. Configure o [Tutorial 10: Sistema de Recomendações](10-sistema-recomendacoes.md)
2. Desenvolva o [Tutorial 11: Dashboard de Estatísticas](11-dashboard-estatisticas.md)
3. Otimize a performance com cache e índices adicionais

---

💡 **Dica**: Use análises de busca para entender o comportamento dos usuários e melhorar continuamente o sistema de descoberta de livros.