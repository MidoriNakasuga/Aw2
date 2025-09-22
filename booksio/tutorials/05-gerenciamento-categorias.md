# 📂 Tutorial 5: Gerenciamento de Categorias e Tags

Este tutorial explica como implementar o sistema completo de categorias e tags, permitindo organização eficiente dos livros e descoberta de conteúdo relacionado.

## 🎯 O que você vai aprender

- Criar e gerenciar categorias hierárquicas
- Sistema de tags flexível e personalizável
- Cores e ícones para identificação visual
- Relacionamentos entre categorias
- Sistema de sugestões automáticas
- Estatísticas de uso e popularidade
- Migração e organização de categorias

## 📋 Pré-requisitos

- Sistema de livros funcionando
- Tabelas `categorias`, `tags` e relacionamentos criados
- Permissões administrativas configuradas

## 🗂️ 1. Estruturas das Tabelas

### Schema das Tabelas de Categorias
```sql
-- Tabela de categorias principais
CREATE TABLE categorias (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(100) NOT NULL UNIQUE,
    descricao TEXT,
    slug VARCHAR(120) UNIQUE,
    cor VARCHAR(7) DEFAULT '#007bff',
    icone VARCHAR(50),
    categoria_pai_id UUID REFERENCES categorias(id),
    ordem INTEGER DEFAULT 0,
    ativa BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de tags flexíveis
CREATE TABLE tags (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(50) NOT NULL UNIQUE,
    slug VARCHAR(60) UNIQUE,
    descricao TEXT,
    cor VARCHAR(7) DEFAULT '#6c757d',
    categoria_sugerida_id UUID REFERENCES categorias(id),
    uso_count INTEGER DEFAULT 0,
    ativa BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Relacionamento livros-tags (muitos para muitos)
CREATE TABLE livros_tags (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    tag_id UUID REFERENCES tags(id) ON DELETE CASCADE,
    relevancia INTEGER DEFAULT 5 CHECK (relevancia >= 1 AND relevancia <= 10),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(livro_id, tag_id)
);

-- Índices para performance
CREATE INDEX idx_categorias_slug ON categorias(slug);
CREATE INDEX idx_categorias_pai ON categorias(categoria_pai_id);
CREATE INDEX idx_tags_slug ON tags(slug);
CREATE INDEX idx_tags_nome ON tags USING gin(to_tsvector('portuguese', nome));
CREATE INDEX idx_livros_tags_livro ON livros_tags(livro_id);
CREATE INDEX idx_livros_tags_tag ON livros_tags(tag_id);

-- Função para gerar slug automaticamente
CREATE OR REPLACE FUNCTION gerar_slug(texto TEXT) 
RETURNS TEXT AS $$
BEGIN
    RETURN lower(regexp_replace(
        unaccent(texto), 
        '[^a-zA-Z0-9\s]', '', 'g'
    ));
END;
$$ LANGUAGE plpgsql;

-- Trigger para gerar slugs automaticamente
CREATE OR REPLACE FUNCTION trigger_gerar_slug() 
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.slug IS NULL OR NEW.slug = '' THEN
        NEW.slug = gerar_slug(NEW.nome);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER categorias_slug_trigger 
    BEFORE INSERT OR UPDATE ON categorias 
    FOR EACH ROW EXECUTE FUNCTION trigger_gerar_slug();

CREATE TRIGGER tags_slug_trigger 
    BEFORE INSERT OR UPDATE ON tags 
    FOR EACH ROW EXECUTE FUNCTION trigger_gerar_slug();
```

## 📂 2. Gerenciamento de Categorias

### Função PHP para Criar Categorias
```php
<?php
function criarCategoria($pdo, $dados_categoria, $usuario_id) {
    try {
        // Validar dados
        $validacao = validarDadosCategoria($dados_categoria);
        if (!$validacao['valida']) {
            return ['sucesso' => false, 'erro' => $validacao['erro']];
        }
        
        // Verificar nome único
        $stmt = $pdo->prepare("SELECT id FROM categorias WHERE nome = ? AND ativa = true");
        $stmt->execute([$dados_categoria['nome']]);
        if ($stmt->fetch()) {
            return ['sucesso' => false, 'erro' => 'Já existe uma categoria com este nome'];
        }
        
        // Verificar categoria pai
        if (!empty($dados_categoria['categoria_pai_id'])) {
            $stmt = $pdo->prepare("SELECT id FROM categorias WHERE id = ? AND ativa = true");
            $stmt->execute([$dados_categoria['categoria_pai_id']]);
            if (!$stmt->fetch()) {
                return ['sucesso' => false, 'erro' => 'Categoria pai não encontrada'];
            }
        }
        
        // Inserir categoria
        $stmt = $pdo->prepare("
            INSERT INTO categorias (nome, descricao, slug, cor, icone, categoria_pai_id, ordem)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            RETURNING id, nome, slug, created_at
        ");
        
        $slug = !empty($dados_categoria['slug']) 
            ? $dados_categoria['slug'] 
            : gerarSlug($dados_categoria['nome']);
        
        $stmt->execute([
            $dados_categoria['nome'],
            $dados_categoria['descricao'] ?? null,
            $slug,
            $dados_categoria['cor'] ?? '#007bff',
            $dados_categoria['icone'] ?? null,
            $dados_categoria['categoria_pai_id'] ?? null,
            $dados_categoria['ordem'] ?? 0
        ]);
        
        $categoria = $stmt->fetch();
        
        return [
            'sucesso' => true,
            'categoria' => $categoria,
            'mensagem' => "Categoria '{$categoria['nome']}' criada com sucesso!"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao criar categoria: ' . $e->getMessage()];
    }
}

function validarDadosCategoria($dados) {
    $erros = [];
    
    // Nome obrigatório
    if (empty(trim($dados['nome']))) {
        $erros[] = 'Nome da categoria é obrigatório';
    } elseif (strlen($dados['nome']) > 100) {
        $erros[] = 'Nome muito longo (máximo 100 caracteres)';
    }
    
    // Validar cor
    if (!empty($dados['cor']) && !preg_match('/^#[0-9A-Fa-f]{6}$/', $dados['cor'])) {
        $erros[] = 'Cor inválida (use formato #RRGGBB)';
    }
    
    // Validar slug se fornecido
    if (!empty($dados['slug'])) {
        if (!preg_match('/^[a-z0-9-]+$/', $dados['slug'])) {
            $erros[] = 'Slug deve conter apenas letras minúsculas, números e hífens';
        }
        if (strlen($dados['slug']) > 120) {
            $erros[] = 'Slug muito longo (máximo 120 caracteres)';
        }
    }
    
    // Validar ordem
    if (!empty($dados['ordem']) && (!is_numeric($dados['ordem']) || $dados['ordem'] < 0)) {
        $erros[] = 'Ordem deve ser um número positivo';
    }
    
    return [
        'valida' => empty($erros),
        'erro' => implode('; ', $erros)
    ];
}

function buscarCategoriasHierarquicas($pdo) {
    // Buscar todas as categorias ativas
    $stmt = $pdo->prepare("
        SELECT 
            c.*,
            COUNT(DISTINCT l.id) as total_livros,
            COUNT(DISTINCT sc.id) as total_subcategorias
        FROM categorias c
        LEFT JOIN livros l ON c.id = l.categoria_id AND l.ativo = true
        LEFT JOIN categorias sc ON c.id = sc.categoria_pai_id AND sc.ativa = true
        WHERE c.ativa = true
        GROUP BY c.id, c.nome, c.descricao, c.slug, c.cor, c.icone, c.categoria_pai_id, c.ordem
        ORDER BY c.categoria_pai_id NULLS FIRST, c.ordem, c.nome
    ");
    
    $stmt->execute();
    $categorias = $stmt->fetchAll();
    
    // Organizar hierarquicamente
    return organizarHierarquia($categorias);
}

function organizarHierarquia($categorias) {
    $hierarquia = [];
    $mapa = [];
    
    // Primeiro, criar mapa de IDs
    foreach ($categorias as $categoria) {
        $categoria['subcategorias'] = [];
        $mapa[$categoria['id']] = $categoria;
    }
    
    // Organizar hierarquia
    foreach ($categorias as $categoria) {
        if ($categoria['categoria_pai_id']) {
            // É subcategoria
            $mapa[$categoria['categoria_pai_id']]['subcategorias'][] = $categoria;
        } else {
            // É categoria principal
            $hierarquia[] = $mapa[$categoria['id']];
        }
    }
    
    return $hierarquia;
}

function editarCategoria($pdo, $categoria_id, $dados_categoria, $usuario_id) {
    try {
        // Verificar se categoria existe
        $stmt = $pdo->prepare("SELECT nome FROM categorias WHERE id = ? AND ativa = true");
        $stmt->execute([$categoria_id]);
        $categoria_atual = $stmt->fetch();
        
        if (!$categoria_atual) {
            return ['sucesso' => false, 'erro' => 'Categoria não encontrada'];
        }
        
        // Validar dados
        $validacao = validarDadosCategoria($dados_categoria);
        if (!$validacao['valida']) {
            return ['sucesso' => false, 'erro' => $validacao['erro']];
        }
        
        // Verificar nome único (exceto a própria categoria)
        if ($dados_categoria['nome'] !== $categoria_atual['nome']) {
            $stmt = $pdo->prepare("
                SELECT id FROM categorias 
                WHERE nome = ? AND id != ? AND ativa = true
            ");
            $stmt->execute([$dados_categoria['nome'], $categoria_id]);
            if ($stmt->fetch()) {
                return ['sucesso' => false, 'erro' => 'Já existe uma categoria com este nome'];
            }
        }
        
        // Verificar se não está tentando ser pai de si mesma
        if (!empty($dados_categoria['categoria_pai_id']) && $dados_categoria['categoria_pai_id'] === $categoria_id) {
            return ['sucesso' => false, 'erro' => 'Uma categoria não pode ser pai de si mesma'];
        }
        
        // Atualizar categoria
        $stmt = $pdo->prepare("
            UPDATE categorias 
            SET nome = ?, descricao = ?, slug = ?, cor = ?, icone = ?, 
                categoria_pai_id = ?, ordem = ?, updated_at = CURRENT_TIMESTAMP
            WHERE id = ?
        ");
        
        $slug = !empty($dados_categoria['slug']) 
            ? $dados_categoria['slug'] 
            : gerarSlug($dados_categoria['nome']);
        
        $stmt->execute([
            $dados_categoria['nome'],
            $dados_categoria['descricao'] ?? null,
            $slug,
            $dados_categoria['cor'] ?? '#007bff',
            $dados_categoria['icone'] ?? null,
            $dados_categoria['categoria_pai_id'] ?? null,
            $dados_categoria['ordem'] ?? 0,
            $categoria_id
        ]);
        
        return [
            'sucesso' => true,
            'mensagem' => "Categoria '{$dados_categoria['nome']}' atualizada com sucesso!"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao atualizar categoria: ' . $e->getMessage()];
    }
}

function gerarSlug($texto) {
    // Remover acentos e caracteres especiais
    $slug = iconv('UTF-8', 'ASCII//TRANSLIT', $texto);
    $slug = strtolower($slug);
    $slug = preg_replace('/[^a-z0-9\s]/', '', $slug);
    $slug = preg_replace('/\s+/', '-', trim($slug));
    return $slug;
}
?>
```

## 🏷️ 3. Sistema de Tags

### Função PHP para Gerenciar Tags
```php
<?php
function criarTag($pdo, $nome_tag, $descricao = null, $cor = '#6c757d') {
    try {
        // Limpar e validar nome
        $nome = trim($nome_tag);
        if (empty($nome)) {
            return ['sucesso' => false, 'erro' => 'Nome da tag é obrigatório'];
        }
        
        if (strlen($nome) > 50) {
            return ['sucesso' => false, 'erro' => 'Nome da tag muito longo (máximo 50 caracteres)'];
        }
        
        // Verificar se já existe
        $stmt = $pdo->prepare("SELECT id FROM tags WHERE nome = ? AND ativa = true");
        $stmt->execute([$nome]);
        if ($stmt->fetch()) {
            return ['sucesso' => false, 'erro' => 'Tag já existe'];
        }
        
        // Inserir nova tag
        $stmt = $pdo->prepare("
            INSERT INTO tags (nome, descricao, cor)
            VALUES (?, ?, ?)
            RETURNING id, nome, slug
        ");
        
        $stmt->execute([$nome, $descricao, $cor]);
        $tag = $stmt->fetch();
        
        return [
            'sucesso' => true,
            'tag' => $tag,
            'mensagem' => "Tag '$nome' criada com sucesso!"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao criar tag: ' . $e->getMessage()];
    }
}

function buscarOuCriarTag($pdo, $nome_tag) {
    $nome = trim($nome_tag);
    
    // Tentar buscar tag existente
    $stmt = $pdo->prepare("SELECT id, nome FROM tags WHERE nome ILIKE ? AND ativa = true");
    $stmt->execute([$nome]);
    $tag = $stmt->fetch();
    
    if ($tag) {
        return ['sucesso' => true, 'tag' => $tag, 'criada' => false];
    }
    
    // Criar nova tag se não existe
    $resultado = criarTag($pdo, $nome);
    if ($resultado['sucesso']) {
        $resultado['criada'] = true;
    }
    
    return $resultado;
}

function associarTagsLivro($pdo, $livro_id, $tags_nomes, $relevancia_padrao = 5) {
    try {
        // Limpar tags existentes do livro
        $stmt = $pdo->prepare("DELETE FROM livros_tags WHERE livro_id = ?");
        $stmt->execute([$livro_id]);
        
        $tags_associadas = [];
        
        foreach ($tags_nomes as $tag_info) {
            if (is_array($tag_info)) {
                $nome = $tag_info['nome'];
                $relevancia = $tag_info['relevancia'] ?? $relevancia_padrao;
            } else {
                $nome = $tag_info;
                $relevancia = $relevancia_padrao;
            }
            
            // Buscar ou criar tag
            $resultado_tag = buscarOuCriarTag($pdo, $nome);
            if (!$resultado_tag['sucesso']) {
                continue; // Pular tags com erro
            }
            
            $tag = $resultado_tag['tag'];
            
            // Associar ao livro
            $stmt = $pdo->prepare("
                INSERT INTO livros_tags (livro_id, tag_id, relevancia)
                VALUES (?, ?, ?)
            ");
            $stmt->execute([$livro_id, $tag['id'], $relevancia]);
            
            // Incrementar contador de uso
            $stmt = $pdo->prepare("
                UPDATE tags SET uso_count = uso_count + 1, updated_at = CURRENT_TIMESTAMP
                WHERE id = ?
            ");
            $stmt->execute([$tag['id']]);
            
            $tags_associadas[] = $tag;
        }
        
        return [
            'sucesso' => true,
            'tags_associadas' => $tags_associadas,
            'mensagem' => count($tags_associadas) . ' tags associadas ao livro'
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao associar tags: ' . $e->getMessage()];
    }
}

function buscarTagsPopulares($pdo, $limite = 20) {
    $stmt = $pdo->prepare("
        SELECT 
            t.id,
            t.nome,
            t.cor,
            t.uso_count,
            COUNT(DISTINCT lt.livro_id) as livros_associados,
            c.nome as categoria_sugerida
        FROM tags t
        LEFT JOIN livros_tags lt ON t.id = lt.tag_id
        LEFT JOIN categorias c ON t.categoria_sugerida_id = c.id
        WHERE t.ativa = true
        GROUP BY t.id, t.nome, t.cor, t.uso_count, c.nome
        ORDER BY t.uso_count DESC, livros_associados DESC
        LIMIT ?
    ");
    
    $stmt->execute([$limite]);
    return $stmt->fetchAll();
}

function sugerirTags($pdo, $texto_referencia, $limite = 10) {
    // Extrair palavras-chave do texto
    $palavras = extrairPalavrasChave($texto_referencia);
    
    if (empty($palavras)) {
        return buscarTagsPopulares($pdo, $limite);
    }
    
    // Buscar tags similares
    $placeholders = str_repeat('?,', count($palavras) - 1) . '?';
    $stmt = $pdo->prepare("
        SELECT 
            t.id,
            t.nome,
            t.cor,
            t.uso_count,
            MAX(similarity(t.nome, ?)) as relevancia
        FROM tags t
        WHERE t.ativa = true
          AND (
            t.nome ILIKE ANY(ARRAY[$placeholders]) OR
            similarity(t.nome, ?) > 0.3
          )
        GROUP BY t.id, t.nome, t.cor, t.uso_count
        ORDER BY relevancia DESC, t.uso_count DESC
        LIMIT ?
    ");
    
    $params = array_merge(
        [$texto_referencia], 
        array_map(function($p) { return "%$p%"; }, $palavras),
        [$texto_referencia, $limite]
    );
    
    $stmt->execute($params);
    return $stmt->fetchAll();
}

function extrairPalavrasChave($texto) {
    // Remover pontuação e converter para minúsculas
    $texto_limpo = strtolower(preg_replace('/[^\p{L}\p{N}\s]/u', ' ', $texto));
    
    // Palavras a ignorar (stop words básicas)
    $stop_words = ['o', 'a', 'os', 'as', 'um', 'uma', 'de', 'do', 'da', 'dos', 'das', 'em', 'no', 'na', 'nos', 'nas', 'para', 'por', 'com', 'sem', 'sob', 'sobre', 'entre', 'até', 'desde', 'durante', 'após', 'antes', 'contra', 'perante', 'segundo', 'conforme', 'como', 'que', 'se', 'quando', 'onde', 'porque', 'assim', 'então', 'mas', 'porém', 'contudo', 'entretanto', 'todavia', 'logo', 'pois', 'portanto', 'além', 'disso', 'isso', 'isto', 'aquilo', 'ele', 'ela', 'eles', 'elas', 'você', 'vocês', 'nós', 'seu', 'sua', 'seus', 'suas', 'meu', 'minha', 'meus', 'minhas', 'nosso', 'nossa', 'nossos', 'nossas'];
    
    // Extrair palavras
    $palavras = preg_split('/\s+/', $texto_limpo);
    $palavras = array_filter($palavras, function($palavra) use ($stop_words) {
        return strlen($palavra) > 2 && !in_array($palavra, $stop_words);
    });
    
    // Retornar palavras mais frequentes
    $contagem = array_count_values($palavras);
    arsort($contagem);
    
    return array_slice(array_keys($contagem), 0, 5);
}
?>
```

## 🎨 4. Interface de Gerenciamento

### HTML para Administrar Categorias
```html
<!-- admin_categorias.php -->
<div class="admin-categorias">
    <div class="admin-header">
        <h1>📂 Gerenciar Categorias</h1>
        <div class="header-acoes">
            <button class="btn-nova-categoria" onclick="abrirModalCategoria()">
                ➕ Nova Categoria
            </button>
            <button class="btn-reorganizar" onclick="ativarReorganizacao()">
                🔄 Reorganizar
            </button>
        </div>
    </div>
    
    <!-- Lista Hierárquica de Categorias -->
    <div class="categorias-hierarquia">
        <?php 
        $categorias_hierarquia = buscarCategoriasHierarquicas($pdo);
        exibirCategoriasHierarquicas($categorias_hierarquia);
        ?>
    </div>
</div>

<?php
function exibirCategoriasHierarquicas($categorias, $nivel = 0) {
    foreach ($categorias as $categoria) {
        $indent = str_repeat('  ', $nivel);
        $cor = htmlspecialchars($categoria['cor']);
        $icone = $categoria['icone'] ? htmlspecialchars($categoria['icone']) : '📁';
        
        echo "<div class='categoria-item nivel-$nivel' data-id='{$categoria['id']}'>";
        echo "  <div class='categoria-info'>";
        echo "    <div class='categoria-visual'>";
        echo "      <div class='categoria-cor' style='background-color: $cor'></div>";
        echo "      <span class='categoria-icone'>$icone</span>";
        echo "    </div>";
        echo "    <div class='categoria-detalhes'>";
        echo "      <h3 class='categoria-nome'>" . htmlspecialchars($categoria['nome']) . "</h3>";
        if ($categoria['descricao']) {
            echo "      <p class='categoria-descricao'>" . htmlspecialchars($categoria['descricao']) . "</p>";
        }
        echo "      <div class='categoria-stats'>";
        echo "        <span class='stat-livros'>📚 {$categoria['total_livros']} livros</span>";
        if ($categoria['total_subcategorias'] > 0) {
            echo "        <span class='stat-subcategorias'>📂 {$categoria['total_subcategorias']} subcategorias</span>";
        }
        echo "      </div>";
        echo "    </div>";
        echo "  </div>";
        echo "  <div class='categoria-acoes'>";
        echo "    <button onclick='editarCategoria(\"{$categoria['id']}\")' title='Editar'>✏️</button>";
        echo "    <button onclick='adicionarSubcategoria(\"{$categoria['id']}\")' title='Adicionar Subcategoria'>➕</button>";
        if ($categoria['total_livros'] == 0) {
            echo "    <button onclick='excluirCategoria(\"{$categoria['id']}\")' title='Excluir'>🗑️</button>";
        }
        echo "    <button class='btn-drag' title='Arrastar para reordenar'>⋮⋮</button>";
        echo "  </div>";
        echo "</div>";
        
        // Exibir subcategorias recursivamente
        if (!empty($categoria['subcategorias'])) {
            exibirCategoriasHierarquicas($categoria['subcategorias'], $nivel + 1);
        }
    }
}
?>

<!-- Modal para Categoria -->
<div id="modal-categoria" class="modal">
    <div class="modal-content">
        <div class="modal-header">
            <h3 id="modal-categoria-titulo">Nova Categoria</h3>
            <span class="modal-close" onclick="fecharModalCategoria()">&times;</span>
        </div>
        
        <form id="form-categoria">
            <input type="hidden" id="categoria-id" name="categoria_id">
            
            <div class="form-group">
                <label for="categoria-nome">Nome*:</label>
                <input type="text" id="categoria-nome" name="nome" required maxlength="100">
            </div>
            
            <div class="form-group">
                <label for="categoria-descricao">Descrição:</label>
                <textarea id="categoria-descricao" name="descricao" rows="3"></textarea>
            </div>
            
            <div class="form-row">
                <div class="form-group">
                    <label for="categoria-pai">Categoria Pai:</label>
                    <select id="categoria-pai" name="categoria_pai_id">
                        <option value="">Categoria principal</option>
                        <?php 
                        $todas_categorias = buscarCategoriasPlanas($pdo);
                        foreach ($todas_categorias as $cat) {
                            echo "<option value='{$cat['id']}'>" . 
                                 str_repeat('— ', $cat['nivel']) . htmlspecialchars($cat['nome']) . 
                                 "</option>";
                        }
                        ?>
                    </select>
                </div>
                
                <div class="form-group">
                    <label for="categoria-ordem">Ordem:</label>
                    <input type="number" id="categoria-ordem" name="ordem" min="0" value="0">
                </div>
            </div>
            
            <div class="form-row">
                <div class="form-group">
                    <label for="categoria-cor">Cor:</label>
                    <div class="cor-selector">
                        <input type="color" id="categoria-cor" name="cor" value="#007bff">
                        <div class="cores-predefinidas">
                            <button type="button" class="cor-preset" data-cor="#007bff" style="background: #007bff"></button>
                            <button type="button" class="cor-preset" data-cor="#28a745" style="background: #28a745"></button>
                            <button type="button" class="cor-preset" data-cor="#dc3545" style="background: #dc3545"></button>
                            <button type="button" class="cor-preset" data-cor="#ffc107" style="background: #ffc107"></button>
                            <button type="button" class="cor-preset" data-cor="#17a2b8" style="background: #17a2b8"></button>
                            <button type="button" class="cor-preset" data-cor="#6f42c1" style="background: #6f42c1"></button>
                        </div>
                    </div>
                </div>
                
                <div class="form-group">
                    <label for="categoria-icone">Ícone:</label>
                    <div class="icone-selector">
                        <input type="text" id="categoria-icone" name="icone" maxlength="50" placeholder="📚">
                        <div class="icones-predefinidos">
                            <button type="button" class="icone-preset" data-icone="📚">📚</button>
                            <button type="button" class="icone-preset" data-icone="📖">📖</button>
                            <button type="button" class="icone-preset" data-icone="🔬">🔬</button>
                            <button type="button" class="icone-preset" data-icone="🎭">🎭</button>
                            <button type="button" class="icone-preset" data-icone="⚔️">⚔️</button>
                            <button type="button" class="icone-preset" data-icone="💝">💝</button>
                            <button type="button" class="icone-preset" data-icone="🏰">🏰</button>
                            <button type="button" class="icone-preset" data-icone="🌟">🌟</button>
                        </div>
                    </div>
                </div>
            </div>
            
            <div class="modal-acoes">
                <button type="submit" class="btn-salvar">💾 Salvar</button>
                <button type="button" class="btn-cancelar" onclick="fecharModalCategoria()">Cancelar</button>
            </div>
        </form>
    </div>
</div>

<!-- Seção de Tags -->
<div class="admin-tags">
    <h2>🏷️ Tags Populares</h2>
    
    <div class="tags-controles">
        <div class="busca-tag">
            <input type="text" id="busca-tag" placeholder="Buscar ou criar tag..." onkeyup="buscarTags()">
            <button onclick="criarTagRapida()">➕ Criar</button>
        </div>
        
        <div class="filtros-tags">
            <select id="filtro-uso" onchange="filtrarTags()">
                <option value="">Todas as tags</option>
                <option value="populares">Mais usadas</option>
                <option value="recentes">Criadas recentemente</option>
                <option value="sem_uso">Sem uso</option>
            </select>
        </div>
    </div>
    
    <div class="tags-lista" id="tags-container">
        <?php $tags_populares = buscarTagsPopulares($pdo, 50); ?>
        <?php foreach ($tags_populares as $tag): ?>
        <div class="tag-item" data-id="<?= $tag['id'] ?>">
            <div class="tag-visual" style="background-color: <?= htmlspecialchars($tag['cor']) ?>">
                <?= htmlspecialchars($tag['nome']) ?>
            </div>
            <div class="tag-stats">
                <span>📚 <?= $tag['livros_associados'] ?></span>
                <span>👆 <?= $tag['uso_count'] ?></span>
            </div>
            <div class="tag-acoes">
                <button onclick="editarTag('<?= $tag['id'] ?>')" title="Editar">✏️</button>
                <button onclick="excluirTag('<?= $tag['id'] ?>')" title="Excluir">🗑️</button>
            </div>
        </div>
        <?php endforeach; ?>
    </div>
</div>

<style>
.admin-categorias {
    max-width: 1200px;
    margin: 0 auto;
    padding: 20px;
}

.admin-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 30px;
    padding: 20px;
    background: white;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
}

.header-acoes {
    display: flex;
    gap: 10px;
}

.btn-nova-categoria, .btn-reorganizar {
    padding: 10px 20px;
    border: none;
    border-radius: 6px;
    cursor: pointer;
    font-weight: 500;
    transition: all 0.3s;
}

.btn-nova-categoria {
    background: #28a745;
    color: white;
}

.btn-reorganizar {
    background: #17a2b8;
    color: white;
}

.categorias-hierarquia {
    background: white;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    padding: 20px;
}

.categoria-item {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 15px;
    margin: 8px 0;
    background: #f8f9fa;
    border-radius: 8px;
    border-left: 4px solid var(--cor-categoria, #007bff);
    transition: all 0.3s;
}

.categoria-item:hover {
    background: #e9ecef;
    transform: translateX(4px);
}

.categoria-item.nivel-1 {
    margin-left: 30px;
    background: #f1f3f4;
}

.categoria-item.nivel-2 {
    margin-left: 60px;
    background: #eff2f3;
}

.categoria-info {
    display: flex;
    align-items: center;
    gap: 15px;
    flex: 1;
}

.categoria-visual {
    display: flex;
    align-items: center;
    gap: 10px;
}

.categoria-cor {
    width: 20px;
    height: 20px;
    border-radius: 50%;
    border: 2px solid white;
    box-shadow: 0 1px 3px rgba(0,0,0,0.3);
}

.categoria-icone {
    font-size: 1.5em;
}

.categoria-detalhes h3 {
    margin: 0 0 5px 0;
    color: #2c3e50;
}

.categoria-descricao {
    margin: 0 0 8px 0;
    color: #6c757d;
    font-size: 0.9em;
}

.categoria-stats {
    display: flex;
    gap: 15px;
    font-size: 0.9em;
    color: #495057;
}

.categoria-acoes {
    display: flex;
    gap: 8px;
    align-items: center;
}

.categoria-acoes button {
    background: none;
    border: 1px solid #dee2e6;
    padding: 6px 8px;
    border-radius: 4px;
    cursor: pointer;
    transition: all 0.3s;
}

.categoria-acoes button:hover {
    background: #e9ecef;
    transform: translateY(-1px);
}

.btn-drag {
    cursor: grab;
    color: #6c757d;
}

.btn-drag:active {
    cursor: grabbing;
}

/* Modal Styles */
.modal {
    display: none;
    position: fixed;
    z-index: 1000;
    left: 0;
    top: 0;
    width: 100%;
    height: 100%;
    background-color: rgba(0,0,0,0.5);
}

.modal-content {
    background-color: white;
    margin: 5% auto;
    border-radius: 8px;
    width: 90%;
    max-width: 600px;
    max-height: 90vh;
    overflow-y: auto;
}

.modal-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 20px 25px;
    border-bottom: 1px solid #eee;
}

.modal-close {
    font-size: 24px;
    font-weight: bold;
    cursor: pointer;
    color: #aaa;
}

.modal form {
    padding: 25px;
}

.form-group {
    margin-bottom: 20px;
}

.form-row {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 20px;
}

.form-group label {
    display: block;
    margin-bottom: 8px;
    font-weight: 500;
    color: #2c3e50;
}

.form-group input,
.form-group textarea,
.form-group select {
    width: 100%;
    padding: 10px;
    border: 2px solid #ddd;
    border-radius: 4px;
    font-size: 1em;
}

.cor-selector, .icone-selector {
    display: flex;
    flex-direction: column;
    gap: 10px;
}

.cores-predefinidas, .icones-predefinidos {
    display: flex;
    gap: 8px;
}

.cor-preset, .icone-preset {
    width: 30px;
    height: 30px;
    border: 2px solid transparent;
    border-radius: 4px;
    cursor: pointer;
    transition: border-color 0.3s;
}

.cor-preset:hover, .icone-preset:hover {
    border-color: #007bff;
}

.icone-preset {
    background: #f8f9fa;
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 1.2em;
}

.modal-acoes {
    display: flex;
    gap: 10px;
    justify-content: flex-end;
    padding-top: 20px;
    border-top: 1px solid #eee;
}

.btn-salvar {
    background: #28a745;
    color: white;
    border: none;
    padding: 10px 20px;
    border-radius: 4px;
    cursor: pointer;
}

.btn-cancelar {
    background: #6c757d;
    color: white;
    border: none;
    padding: 10px 20px;
    border-radius: 4px;
    cursor: pointer;
}

/* Tags Section */
.admin-tags {
    margin-top: 40px;
    background: white;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    padding: 25px;
}

.tags-controles {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 20px;
    gap: 20px;
}

.busca-tag {
    display: flex;
    gap: 10px;
    flex: 1;
    max-width: 400px;
}

.busca-tag input {
    flex: 1;
    padding: 8px 12px;
    border: 2px solid #ddd;
    border-radius: 4px;
}

.busca-tag button {
    background: #28a745;
    color: white;
    border: none;
    padding: 8px 16px;
    border-radius: 4px;
    cursor: pointer;
}

.tags-lista {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(200px, 1fr));
    gap: 15px;
}

.tag-item {
    display: flex;
    flex-direction: column;
    background: #f8f9fa;
    border-radius: 8px;
    padding: 15px;
    transition: transform 0.3s;
}

.tag-item:hover {
    transform: translateY(-2px);
    box-shadow: 0 4px 15px rgba(0,0,0,0.1);
}

.tag-visual {
    color: white;
    padding: 8px 12px;
    border-radius: 20px;
    text-align: center;
    font-weight: 500;
    margin-bottom: 10px;
}

.tag-stats {
    display: flex;
    justify-content: space-between;
    font-size: 0.9em;
    color: #6c757d;
    margin-bottom: 10px;
}

.tag-acoes {
    display: flex;
    gap: 8px;
    justify-content: center;
}

.tag-acoes button {
    background: none;
    border: 1px solid #dee2e6;
    padding: 4px 8px;
    border-radius: 4px;
    cursor: pointer;
}

@media (max-width: 768px) {
    .form-row {
        grid-template-columns: 1fr;
    }
    
    .tags-controles {
        flex-direction: column;
        align-items: stretch;
    }
    
    .categoria-item {
        flex-direction: column;
        align-items: stretch;
        gap: 15px;
    }
    
    .categoria-info {
        flex-direction: column;
        align-items: stretch;
        gap: 10px;
    }
}
</style>

<script>
// Função para abrir modal de categoria
function abrirModalCategoria(categoriaId = null) {
    const modal = document.getElementById('modal-categoria');
    const titulo = document.getElementById('modal-categoria-titulo');
    const form = document.getElementById('form-categoria');
    
    if (categoriaId) {
        titulo.textContent = 'Editar Categoria';
        // Carregar dados da categoria via AJAX
        carregarDadosCategoria(categoriaId);
    } else {
        titulo.textContent = 'Nova Categoria';
        form.reset();
        document.getElementById('categoria-id').value = '';
    }
    
    modal.style.display = 'block';
}

// Função para fechar modal
function fecharModalCategoria() {
    document.getElementById('modal-categoria').style.display = 'none';
}

// Função para editar categoria
function editarCategoria(categoriaId) {
    abrirModalCategoria(categoriaId);
}

// Função para adicionar subcategoria
function adicionarSubcategoria(categoriaPaiId) {
    abrirModalCategoria();
    document.getElementById('categoria-pai').value = categoriaPaiId;
}

// Função para excluir categoria
function excluirCategoria(categoriaId) {
    if (confirm('Tem certeza que deseja excluir esta categoria?')) {
        fetch('excluir_categoria.php', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ categoria_id: categoriaId })
        })
        .then(response => response.json())
        .then(data => {
            if (data.sucesso) {
                location.reload();
            } else {
                alert(data.erro);
            }
        });
    }
}

// Event listeners para cores e ícones predefinidos
document.querySelectorAll('.cor-preset').forEach(button => {
    button.addEventListener('click', function() {
        const cor = this.dataset.cor;
        document.getElementById('categoria-cor').value = cor;
        
        // Atualizar seleção visual
        document.querySelectorAll('.cor-preset').forEach(btn => btn.style.border = '2px solid transparent');
        this.style.border = '2px solid #2c3e50';
    });
});

document.querySelectorAll('.icone-preset').forEach(button => {
    button.addEventListener('click', function() {
        const icone = this.dataset.icone;
        document.getElementById('categoria-icone').value = icone;
    });
});

// Submissão do formulário de categoria
document.getElementById('form-categoria').addEventListener('submit', function(e) {
    e.preventDefault();
    
    const formData = new FormData(this);
    const isEdit = formData.get('categoria_id');
    
    fetch(isEdit ? 'editar_categoria.php' : 'criar_categoria.php', {
        method: 'POST',
        body: formData
    })
    .then(response => response.json())
    .then(data => {
        if (data.sucesso) {
            location.reload();
        } else {
            alert(data.erro);
        }
    });
});

// Funções para tags
function buscarTags() {
    const termo = document.getElementById('busca-tag').value;
    // Implementar busca via AJAX
    if (termo.length >= 2) {
        fetch(`buscar_tags.php?termo=${encodeURIComponent(termo)}`)
            .then(response => response.json())
            .then(data => {
                atualizarListaTags(data.tags);
            });
    }
}

function criarTagRapida() {
    const nome = document.getElementById('busca-tag').value.trim();
    if (!nome) {
        alert('Digite o nome da tag');
        return;
    }
    
    fetch('criar_tag.php', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ nome: nome })
    })
    .then(response => response.json())
    .then(data => {
        if (data.sucesso) {
            location.reload();
        } else {
            alert(data.erro);
        }
    });
}

function editarTag(tagId) {
    // Implementar modal de edição de tag
    console.log('Editar tag:', tagId);
}

function excluirTag(tagId) {
    if (confirm('Tem certeza que deseja excluir esta tag?')) {
        fetch('excluir_tag.php', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ tag_id: tagId })
        })
        .then(response => response.json())
        .then(data => {
            if (data.sucesso) {
                location.reload();
            } else {
                alert(data.erro);
            }
        });
    }
}

// Fechar modal ao clicar fora
window.addEventListener('click', function(event) {
    const modal = document.getElementById('modal-categoria');
    if (event.target === modal) {
        fecharModalCategoria();
    }
});
</script>
```

## 🚀 Próximos Passos

Após implementar o gerenciamento de categorias e tags:
1. Configure o [Tutorial 10: Sistema de Recomendações](10-sistema-recomendacoes.md)
2. Implemente análise automática de texto para sugestão de tags
3. Desenvolva relatórios de uso e popularidade de categorias

---

💡 **Dica**: Mantenha um equilíbrio entre categorias estruturadas e tags flexíveis para oferecer tanto organização quanto descoberta espontânea de conteúdo.