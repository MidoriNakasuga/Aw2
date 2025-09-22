# ❤️ Tutorial 8: Sistema de Favoritos

Este tutorial explica como implementar um sistema completo de favoritos, permitindo que usuários criem listas personalizadas de livros preferidos e organizem suas descobertas literárias.

## 🎯 O que você vai aprender

- Adicionar e remover livros dos favoritos
- Criar múltiplas listas de favoritos temáticas
- Compartilhar listas de favoritos com outros usuários
- Sistema de tags personalizáveis para organização
- Exportar listas de favoritos
- Notificações para novos livros de autores favoritos
- Estatísticas e insights sobre preferências

## 📋 Pré-requisitos

- Sistema de usuários funcionando
- Tabela `favoritos` criada no banco de dados
- Livros e autores cadastrados no sistema
- Usuário autenticado

## 🗂️ 1. Estrutura das Tabelas

### Schema das Tabelas de Favoritos
```sql
-- Tabela principal de favoritos
CREATE TABLE favoritos (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    lista_id UUID REFERENCES listas_favoritos(id) ON DELETE CASCADE,
    notas_pessoais TEXT,
    data_adicao TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(usuario_id, livro_id, lista_id)
);

-- Tabela de listas de favoritos personalizadas
CREATE TABLE listas_favoritos (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    nome VARCHAR(100) NOT NULL,
    descricao TEXT,
    cor VARCHAR(7) DEFAULT '#007bff',
    publica BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(usuario_id, nome)
);

-- Tabela de compartilhamento de listas
CREATE TABLE listas_compartilhadas (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lista_id UUID REFERENCES listas_favoritos(id) ON DELETE CASCADE,
    codigo_compartilhamento VARCHAR(32) UNIQUE DEFAULT encode(gen_random_bytes(16), 'hex'),
    expira_em TIMESTAMP,
    acessos INTEGER DEFAULT 0,
    max_acessos INTEGER,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Índices para performance
CREATE INDEX idx_favoritos_usuario ON favoritos(usuario_id);
CREATE INDEX idx_favoritos_livro ON favoritos(livro_id);
CREATE INDEX idx_favoritos_lista ON favoritos(lista_id);
CREATE INDEX idx_listas_usuario ON listas_favoritos(usuario_id);
CREATE INDEX idx_listas_publicas ON listas_favoritos(publica);
```

## ❤️ 2. Adicionar/Remover dos Favoritos

### Função PHP para Gerenciar Favoritos
```php
<?php
function adicionarFavorito($pdo, $usuario_id, $livro_id, $lista_id = null, $notas = null) {
    try {
        // Verificar se o livro existe
        $stmt = $pdo->prepare("
            SELECT id, titulo FROM livros 
            WHERE id = ? AND ativo = true
        ");
        $stmt->execute([$livro_id]);
        $livro = $stmt->fetch();
        
        if (!$livro) {
            return ['sucesso' => false, 'erro' => 'Livro não encontrado'];
        }
        
        // Se não especificou lista, usar lista padrão
        if (!$lista_id) {
            $lista_id = obterListaPadrao($pdo, $usuario_id);
        }
        
        // Verificar se já está nos favoritos
        $stmt = $pdo->prepare("
            SELECT id FROM favoritos 
            WHERE usuario_id = ? AND livro_id = ? AND lista_id = ?
        ");
        $stmt->execute([$usuario_id, $livro_id, $lista_id]);
        
        if ($stmt->fetch()) {
            return ['sucesso' => false, 'erro' => 'Livro já está na lista de favoritos'];
        }
        
        // Adicionar aos favoritos
        $stmt = $pdo->prepare("
            INSERT INTO favoritos (usuario_id, livro_id, lista_id, notas_pessoais)
            VALUES (?, ?, ?, ?)
            RETURNING id, data_adicao
        ");
        
        $stmt->execute([$usuario_id, $livro_id, $lista_id, $notas]);
        $favorito = $stmt->fetch();
        
        return [
            'sucesso' => true,
            'favorito_id' => $favorito['id'],
            'mensagem' => "'{$livro['titulo']}' foi adicionado aos seus favoritos!"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao adicionar favorito: ' . $e->getMessage()];
    }
}

function removerFavorito($pdo, $usuario_id, $livro_id, $lista_id = null) {
    try {
        // Construir condição baseada nos parâmetros
        if ($lista_id) {
            $where = "usuario_id = ? AND livro_id = ? AND lista_id = ?";
            $params = [$usuario_id, $livro_id, $lista_id];
        } else {
            $where = "usuario_id = ? AND livro_id = ?";
            $params = [$usuario_id, $livro_id];
        }
        
        // Buscar informações antes de remover
        $stmt = $pdo->prepare("
            SELECT f.id, l.titulo
            FROM favoritos f
            INNER JOIN livros l ON f.livro_id = l.id
            WHERE $where
        ");
        $stmt->execute($params);
        $favorito = $stmt->fetch();
        
        if (!$favorito) {
            return ['sucesso' => false, 'erro' => 'Favorito não encontrado'];
        }
        
        // Remover dos favoritos
        $stmt = $pdo->prepare("DELETE FROM favoritos WHERE $where");
        $stmt->execute($params);
        
        if ($stmt->rowCount() > 0) {
            return [
                'sucesso' => true,
                'mensagem' => "'{$favorito['titulo']}' foi removido dos seus favoritos"
            ];
        } else {
            return ['sucesso' => false, 'erro' => 'Não foi possível remover o favorito'];
        }
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao remover favorito: ' . $e->getMessage()];
    }
}

function verificarFavorito($pdo, $usuario_id, $livro_id) {
    $stmt = $pdo->prepare("
        SELECT 
            f.id,
            f.lista_id,
            f.notas_pessoais,
            f.data_adicao,
            lf.nome as lista_nome,
            lf.cor as lista_cor
        FROM favoritos f
        INNER JOIN listas_favoritos lf ON f.lista_id = lf.id
        WHERE f.usuario_id = ? AND f.livro_id = ?
    ");
    
    $stmt->execute([$usuario_id, $livro_id]);
    return $stmt->fetch();
}

function obterListaPadrao($pdo, $usuario_id) {
    // Buscar lista padrão
    $stmt = $pdo->prepare("
        SELECT id FROM listas_favoritos 
        WHERE usuario_id = ? AND nome = 'Meus Favoritos'
    ");
    $stmt->execute([$usuario_id]);
    $lista = $stmt->fetch();
    
    if ($lista) {
        return $lista['id'];
    }
    
    // Criar lista padrão se não existir
    $stmt = $pdo->prepare("
        INSERT INTO listas_favoritos (usuario_id, nome, descricao, cor)
        VALUES (?, 'Meus Favoritos', 'Lista padrão de livros favoritos', '#e74c3c')
        RETURNING id
    ");
    $stmt->execute([$usuario_id]);
    $nova_lista = $stmt->fetch();
    
    return $nova_lista['id'];
}
?>
```

## 📝 3. Gerenciamento de Listas

### Função PHP para Criar e Gerenciar Listas
```php
<?php
function criarLista($pdo, $usuario_id, $nome, $descricao = null, $cor = '#007bff', $publica = false) {
    try {
        // Validar nome
        if (empty(trim($nome))) {
            return ['sucesso' => false, 'erro' => 'Nome da lista é obrigatório'];
        }
        
        if (strlen($nome) > 100) {
            return ['sucesso' => false, 'erro' => 'Nome muito longo (máximo 100 caracteres)'];
        }
        
        // Verificar se já existe lista com esse nome
        $stmt = $pdo->prepare("
            SELECT id FROM listas_favoritos 
            WHERE usuario_id = ? AND nome = ?
        ");
        $stmt->execute([$usuario_id, $nome]);
        
        if ($stmt->fetch()) {
            return ['sucesso' => false, 'erro' => 'Já existe uma lista com esse nome'];
        }
        
        // Validar cor
        if (!preg_match('/^#[0-9A-Fa-f]{6}$/', $cor)) {
            $cor = '#007bff'; // Cor padrão se inválida
        }
        
        // Criar lista
        $stmt = $pdo->prepare("
            INSERT INTO listas_favoritos (usuario_id, nome, descricao, cor, publica)
            VALUES (?, ?, ?, ?, ?)
            RETURNING id, created_at
        ");
        
        $stmt->execute([$usuario_id, $nome, $descricao, $cor, $publica]);
        $lista = $stmt->fetch();
        
        return [
            'sucesso' => true,
            'lista_id' => $lista['id'],
            'mensagem' => "Lista '$nome' foi criada com sucesso!"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao criar lista: ' . $e->getMessage()];
    }
}

function editarLista($pdo, $lista_id, $usuario_id, $nome, $descricao = null, $cor = '#007bff', $publica = false) {
    try {
        // Verificar se a lista pertence ao usuário
        $stmt = $pdo->prepare("
            SELECT nome FROM listas_favoritos 
            WHERE id = ? AND usuario_id = ?
        ");
        $stmt->execute([$lista_id, $usuario_id]);
        $lista_atual = $stmt->fetch();
        
        if (!$lista_atual) {
            return ['sucesso' => false, 'erro' => 'Lista não encontrada ou sem permissão'];
        }
        
        // Verificar nome único (exceto a própria lista)
        if ($nome !== $lista_atual['nome']) {
            $stmt = $pdo->prepare("
                SELECT id FROM listas_favoritos 
                WHERE usuario_id = ? AND nome = ? AND id != ?
            ");
            $stmt->execute([$usuario_id, $nome, $lista_id]);
            
            if ($stmt->fetch()) {
                return ['sucesso' => false, 'erro' => 'Já existe uma lista com esse nome'];
            }
        }
        
        // Validar cor
        if (!preg_match('/^#[0-9A-Fa-f]{6}$/', $cor)) {
            $cor = '#007bff';
        }
        
        // Atualizar lista
        $stmt = $pdo->prepare("
            UPDATE listas_favoritos 
            SET nome = ?, descricao = ?, cor = ?, publica = ?, updated_at = CURRENT_TIMESTAMP
            WHERE id = ? AND usuario_id = ?
        ");
        
        $stmt->execute([$nome, $descricao, $cor, $publica, $lista_id, $usuario_id]);
        
        return [
            'sucesso' => true,
            'mensagem' => "Lista '$nome' foi atualizada com sucesso!"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao editar lista: ' . $e->getMessage()];
    }
}

function excluirLista($pdo, $lista_id, $usuario_id) {
    try {
        // Verificar se a lista pertence ao usuário
        $stmt = $pdo->prepare("
            SELECT nome, 
                   COUNT(f.id) as total_favoritos
            FROM listas_favoritos lf
            LEFT JOIN favoritos f ON lf.id = f.lista_id
            WHERE lf.id = ? AND lf.usuario_id = ?
            GROUP BY lf.nome
        ");
        $stmt->execute([$lista_id, $usuario_id]);
        $lista = $stmt->fetch();
        
        if (!$lista) {
            return ['sucesso' => false, 'erro' => 'Lista não encontrada'];
        }
        
        // Não permitir excluir se for a lista padrão
        if ($lista['nome'] === 'Meus Favoritos') {
            return ['sucesso' => false, 'erro' => 'Não é possível excluir a lista padrão'];
        }
        
        $pdo->beginTransaction();
        
        // Mover favoritos para lista padrão se houver
        if ($lista['total_favoritos'] > 0) {
            $lista_padrao_id = obterListaPadrao($pdo, $usuario_id);
            
            $stmt = $pdo->prepare("
                UPDATE favoritos 
                SET lista_id = ?, updated_at = CURRENT_TIMESTAMP
                WHERE lista_id = ?
            ");
            $stmt->execute([$lista_padrao_id, $lista_id]);
        }
        
        // Excluir lista
        $stmt = $pdo->prepare("DELETE FROM listas_favoritos WHERE id = ? AND usuario_id = ?");
        $stmt->execute([$lista_id, $usuario_id]);
        
        $pdo->commit();
        
        return [
            'sucesso' => true,
            'mensagem' => "Lista '{$lista['nome']}' foi excluída. Livros movidos para 'Meus Favoritos'."
        ];
        
    } catch (PDOException $e) {
        $pdo->rollBack();
        return ['sucesso' => false, 'erro' => 'Erro ao excluir lista: ' . $e->getMessage()];
    }
}

function buscarListasUsuario($pdo, $usuario_id) {
    $stmt = $pdo->prepare("
        SELECT 
            lf.id,
            lf.nome,
            lf.descricao,
            lf.cor,
            lf.publica,
            lf.created_at,
            COUNT(f.id) as total_livros,
            STRING_AGG(DISTINCT l.titulo, ', ' ORDER BY l.titulo LIMIT 3) as primeiros_titulos
        FROM listas_favoritos lf
        LEFT JOIN favoritos f ON lf.id = f.lista_id
        LEFT JOIN livros l ON f.livro_id = l.id AND l.ativo = true
        WHERE lf.usuario_id = ?
        GROUP BY lf.id, lf.nome, lf.descricao, lf.cor, lf.publica, lf.created_at
        ORDER BY lf.nome
    ");
    
    $stmt->execute([$usuario_id]);
    return $stmt->fetchAll();
}
?>
```

## 🎨 4. Interface de Favoritos

### HTML para Gerenciar Favoritos
```html
<!-- meus_favoritos.php -->
<div class="favoritos-container">
    <div class="favoritos-header">
        <h1>❤️ Meus Favoritos</h1>
        
        <div class="header-acoes">
            <button class="btn-criar-lista" onclick="abrirModalCriarLista()">
                ➕ Nova Lista
            </button>
            <button class="btn-exportar" onclick="exportarFavoritos()">
                📤 Exportar
            </button>
        </div>
    </div>
    
    <!-- Navegação entre Listas -->
    <div class="listas-navegacao">
        <?php $listas = buscarListasUsuario($pdo, $usuario_logado['id']); ?>
        
        <?php foreach ($listas as $lista): ?>
        <div class="lista-tab <?= ($_GET['lista'] ?? $listas[0]['id']) == $lista['id'] ? 'ativa' : '' ?>" 
             onclick="selecionarLista('<?= $lista['id'] ?>')">
            <div class="lista-cor" style="background-color: <?= $lista['cor'] ?>"></div>
            <div class="lista-info">
                <div class="lista-nome"><?= htmlspecialchars($lista['nome']) ?></div>
                <div class="lista-contagem"><?= $lista['total_livros'] ?> livros</div>
            </div>
            
            <?php if ($lista['nome'] !== 'Meus Favoritos'): ?>
            <div class="lista-acoes">
                <button onclick="editarLista('<?= $lista['id'] ?>')" title="Editar">✏️</button>
                <button onclick="excluirLista('<?= $lista['id'] ?>')" title="Excluir">🗑️</button>
            </div>
            <?php endif; ?>
        </div>
        <?php endforeach; ?>
    </div>
    
    <!-- Conteúdo da Lista Selecionada -->
    <?php 
    $lista_atual_id = $_GET['lista'] ?? $listas[0]['id'];
    $favoritos = buscarFavoritosLista($pdo, $lista_atual_id, $usuario_logado['id']);
    $lista_atual = array_filter($listas, function($l) use ($lista_atual_id) { 
        return $l['id'] == $lista_atual_id; 
    })[0];
    ?>
    
    <div class="lista-conteudo">
        <div class="lista-detalhes">
            <h2 style="color: <?= $lista_atual['cor'] ?>">
                <?= htmlspecialchars($lista_atual['nome']) ?>
            </h2>
            
            <?php if ($lista_atual['descricao']): ?>
            <p class="lista-descricao"><?= htmlspecialchars($lista_atual['descricao']) ?></p>
            <?php endif; ?>
            
            <div class="lista-estatisticas">
                <span>📚 <?= count($favoritos) ?> livros</span>
                <span>📅 Criada em <?= date('d/m/Y', strtotime($lista_atual['created_at'])) ?></span>
                <?php if ($lista_atual['publica']): ?>
                <span class="lista-publica">🌍 Lista pública</span>
                <?php endif; ?>
            </div>
            
            <?php if ($lista_atual['publica']): ?>
            <div class="compartilhamento">
                <button onclick="copiarLinkCompartilhamento('<?= $lista_atual_id ?>')">
                    🔗 Copiar link de compartilhamento
                </button>
            </div>
            <?php endif; ?>
        </div>
        
        <!-- Lista de Livros Favoritos -->
        <?php if (empty($favoritos)): ?>
        <div class="lista-vazia">
            <div class="vazia-icone">📚</div>
            <h3>Lista vazia</h3>
            <p>Adicione livros aos seus favoritos para começar a organizar sua biblioteca pessoal.</p>
            <a href="buscar.php" class="btn-explorar">🔍 Explorar Livros</a>
        </div>
        
        <?php else: ?>
        <div class="favoritos-grid">
            <?php foreach ($favoritos as $favorito): ?>
            <div class="favorito-item">
                <div class="livro-capa">
                    <?php if ($favorito['capa_url']): ?>
                    <img src="<?= htmlspecialchars($favorito['capa_url']) ?>" 
                         alt="Capa de <?= htmlspecialchars($favorito['titulo']) ?>"
                         loading="lazy">
                    <?php else: ?>
                    <div class="capa-placeholder">📚</div>
                    <?php endif; ?>
                    
                    <div class="capa-overlay">
                        <a href="detalhes_livro.php?id=<?= $favorito['livro_id'] ?>" 
                           class="btn-ver-detalhes">Ver Detalhes</a>
                        <button onclick="removerFavorito('<?= $favorito['livro_id'] ?>', '<?= $lista_atual_id ?>')" 
                                class="btn-remover-favorito">❌</button>
                    </div>
                </div>
                
                <div class="livro-info">
                    <h4 class="livro-titulo">
                        <a href="detalhes_livro.php?id=<?= $favorito['livro_id'] ?>">
                            <?= htmlspecialchars($favorito['titulo']) ?>
                        </a>
                    </h4>
                    
                    <?php if ($favorito['autores']): ?>
                    <p class="livro-autores"><?= htmlspecialchars($favorito['autores']) ?></p>
                    <?php endif; ?>
                    
                    <?php if ($favorito['categoria_nome']): ?>
                    <span class="livro-categoria"><?= htmlspecialchars($favorito['categoria_nome']) ?></span>
                    <?php endif; ?>
                    
                    <div class="favorito-meta">
                        <span class="data-adicao">
                            ❤️ <?= date('d/m/Y', strtotime($favorito['data_adicao'])) ?>
                        </span>
                        
                        <?php if ($favorito['media_avaliacoes'] > 0): ?>
                        <span class="avaliacao">
                            ⭐ <?= number_format($favorito['media_avaliacoes'], 1) ?>
                        </span>
                        <?php endif; ?>
                    </div>
                    
                    <?php if ($favorito['notas_pessoais']): ?>
                    <div class="notas-pessoais">
                        <strong>Suas notas:</strong>
                        <p><?= nl2br(htmlspecialchars($favorito['notas_pessoais'])) ?></p>
                        <button onclick="editarNotas('<?= $favorito['id'] ?>')" class="btn-editar-notas">✏️ Editar</button>
                    </div>
                    <?php else: ?>
                    <button onclick="adicionarNotas('<?= $favorito['id'] ?>')" class="btn-adicionar-notas">
                        ➕ Adicionar notas
                    </button>
                    <?php endif; ?>
                </div>
                
                <div class="favorito-acoes">
                    <div class="dropdown">
                        <button class="btn-mover" onclick="toggleDropdown('dropdown-<?= $favorito['id'] ?>')">
                            📁 Mover para...
                        </button>
                        <div class="dropdown-menu" id="dropdown-<?= $favorito['id'] ?>">
                            <?php foreach ($listas as $lista_opcao): ?>
                                <?php if ($lista_opcao['id'] !== $lista_atual_id): ?>
                                <button onclick="moverFavorito('<?= $favorito['livro_id'] ?>', '<?= $lista_opcao['id'] ?>')">
                                    <div class="lista-cor-mini" style="background: <?= $lista_opcao['cor'] ?>"></div>
                                    <?= htmlspecialchars($lista_opcao['nome']) ?>
                                </button>
                                <?php endif; ?>
                            <?php endforeach; ?>
                        </div>
                    </div>
                </div>
            </div>
            <?php endforeach; ?>
        </div>
        <?php endif; ?>
    </div>
</div>

<!-- Modal para Criar/Editar Lista -->
<div id="modal-lista" class="modal">
    <div class="modal-content">
        <div class="modal-header">
            <h3 id="modal-titulo">Nova Lista</h3>
            <span class="modal-close" onclick="fecharModal()">&times;</span>
        </div>
        
        <form id="form-lista">
            <input type="hidden" id="lista-id" name="lista_id">
            
            <div class="form-group">
                <label for="lista-nome">Nome da Lista:</label>
                <input type="text" id="lista-nome" name="nome" required maxlength="100">
            </div>
            
            <div class="form-group">
                <label for="lista-descricao">Descrição (opcional):</label>
                <textarea id="lista-descricao" name="descricao" rows="3"></textarea>
            </div>
            
            <div class="form-group">
                <label for="lista-cor">Cor da Lista:</label>
                <div class="cores-predefinidas">
                    <button type="button" class="cor-opcao" data-cor="#e74c3c" style="background: #e74c3c"></button>
                    <button type="button" class="cor-opcao" data-cor="#3498db" style="background: #3498db"></button>
                    <button type="button" class="cor-opcao" data-cor="#2ecc71" style="background: #2ecc71"></button>
                    <button type="button" class="cor-opcao" data-cor="#f39c12" style="background: #f39c12"></button>
                    <button type="button" class="cor-opcao" data-cor="#9b59b6" style="background: #9b59b6"></button>
                    <button type="button" class="cor-opcao" data-cor="#1abc9c" style="background: #1abc9c"></button>
                </div>
                <input type="color" id="lista-cor" name="cor" value="#007bff">
            </div>
            
            <div class="form-group">
                <label>
                    <input type="checkbox" id="lista-publica" name="publica" value="1">
                    Tornar lista pública (outros usuários podem ver)
                </label>
            </div>
            
            <div class="modal-acoes">
                <button type="submit" class="btn-salvar">💾 Salvar</button>
                <button type="button" class="btn-cancelar" onclick="fecharModal()">Cancelar</button>
            </div>
        </form>
    </div>
</div>

<!-- Modal para Notas Pessoais -->
<div id="modal-notas" class="modal">
    <div class="modal-content">
        <div class="modal-header">
            <h3>Notas Pessoais</h3>
            <span class="modal-close" onclick="fecharModalNotas()">&times;</span>
        </div>
        
        <form id="form-notas">
            <input type="hidden" id="favorito-id" name="favorito_id">
            
            <div class="form-group">
                <label for="notas-texto">Suas anotações sobre este livro:</label>
                <textarea id="notas-texto" name="notas" rows="6" 
                         placeholder="Suas impressões, citações favoritas, reflexões..."></textarea>
            </div>
            
            <div class="modal-acoes">
                <button type="submit" class="btn-salvar">💾 Salvar Notas</button>
                <button type="button" class="btn-cancelar" onclick="fecharModalNotas()">Cancelar</button>
            </div>
        </form>
    </div>
</div>

<style>
.favoritos-container {
    max-width: 1200px;
    margin: 0 auto;
    padding: 20px;
}

.favoritos-header {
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

.btn-criar-lista, .btn-exportar {
    padding: 10px 20px;
    border: none;
    border-radius: 6px;
    cursor: pointer;
    transition: background 0.3s;
}

.btn-criar-lista {
    background: #28a745;
    color: white;
}

.btn-criar-lista:hover {
    background: #218838;
}

.btn-exportar {
    background: #17a2b8;
    color: white;
}

.btn-exportar:hover {
    background: #138496;
}

.listas-navegacao {
    display: flex;
    gap: 10px;
    margin-bottom: 20px;
    padding: 10px 0;
    overflow-x: auto;
}

.lista-tab {
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 15px 20px;
    background: white;
    border-radius: 8px;
    box-shadow: 0 2px 5px rgba(0,0,0,0.1);
    cursor: pointer;
    transition: transform 0.3s, box-shadow 0.3s;
    min-width: 200px;
    position: relative;
}

.lista-tab:hover {
    transform: translateY(-2px);
    box-shadow: 0 4px 15px rgba(0,0,0,0.15);
}

.lista-tab.ativa {
    border: 2px solid #007bff;
    box-shadow: 0 4px 15px rgba(0,123,255,0.3);
}

.lista-cor {
    width: 16px;
    height: 16px;
    border-radius: 50%;
    flex-shrink: 0;
}

.lista-info {
    flex: 1;
}

.lista-nome {
    font-weight: 500;
    color: #2c3e50;
    margin-bottom: 2px;
}

.lista-contagem {
    font-size: 0.9em;
    color: #7f8c8d;
}

.lista-acoes {
    display: flex;
    gap: 5px;
}

.lista-acoes button {
    background: none;
    border: none;
    cursor: pointer;
    padding: 5px;
    border-radius: 4px;
    transition: background 0.3s;
}

.lista-acoes button:hover {
    background: rgba(0,0,0,0.1);
}

.lista-conteudo {
    background: white;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    overflow: hidden;
}

.lista-detalhes {
    padding: 25px;
    border-bottom: 1px solid #eee;
}

.lista-detalhes h2 {
    margin: 0 0 10px 0;
}

.lista-descricao {
    color: #6c757d;
    margin: 10px 0;
}

.lista-estatisticas {
    display: flex;
    gap: 20px;
    margin: 15px 0;
    font-size: 0.9em;
    color: #6c757d;
}

.lista-publica {
    color: #28a745;
    font-weight: 500;
}

.compartilhamento {
    margin-top: 15px;
}

.compartilhamento button {
    background: #17a2b8;
    color: white;
    border: none;
    padding: 8px 16px;
    border-radius: 4px;
    cursor: pointer;
}

.lista-vazia {
    padding: 60px 20px;
    text-align: center;
    color: #6c757d;
}

.vazia-icone {
    font-size: 4em;
    margin-bottom: 20px;
}

.btn-explorar {
    display: inline-block;
    margin-top: 20px;
    padding: 12px 24px;
    background: #007bff;
    color: white;
    text-decoration: none;
    border-radius: 6px;
    transition: background 0.3s;
}

.btn-explorar:hover {
    background: #0056b3;
}

.favoritos-grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(300px, 1fr));
    gap: 20px;
    padding: 20px;
}

.favorito-item {
    background: #f8f9fa;
    border-radius: 8px;
    overflow: hidden;
    transition: transform 0.3s, box-shadow 0.3s;
}

.favorito-item:hover {
    transform: translateY(-2px);
    box-shadow: 0 4px 15px rgba(0,0,0,0.15);
}

.livro-capa {
    position: relative;
    height: 200px;
    background: #dee2e6;
}

.livro-capa img {
    width: 100%;
    height: 100%;
    object-fit: cover;
}

.capa-placeholder {
    width: 100%;
    height: 100%;
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 3em;
    color: #6c757d;
}

.capa-overlay {
    position: absolute;
    top: 0;
    left: 0;
    right: 0;
    bottom: 0;
    background: rgba(0,0,0,0.7);
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 10px;
    opacity: 0;
    transition: opacity 0.3s;
}

.favorito-item:hover .capa-overlay {
    opacity: 1;
}

.btn-ver-detalhes {
    padding: 8px 16px;
    background: #007bff;
    color: white;
    text-decoration: none;
    border-radius: 4px;
    font-size: 0.9em;
}

.btn-remover-favorito {
    background: #dc3545;
    color: white;
    border: none;
    padding: 8px;
    border-radius: 4px;
    cursor: pointer;
    font-size: 0.8em;
}

.livro-info {
    padding: 20px;
}

.livro-titulo {
    margin: 0 0 8px 0;
    font-size: 1.1em;
}

.livro-titulo a {
    color: #2c3e50;
    text-decoration: none;
}

.livro-titulo a:hover {
    color: #007bff;
}

.livro-autores {
    color: #6c757d;
    margin: 0 0 10px 0;
    font-size: 0.9em;
}

.livro-categoria {
    background: #007bff;
    color: white;
    padding: 2px 8px;
    border-radius: 12px;
    font-size: 0.8em;
}

.favorito-meta {
    display: flex;
    justify-content: space-between;
    margin: 15px 0;
    font-size: 0.9em;
    color: #6c757d;
}

.notas-pessoais {
    margin-top: 15px;
    padding: 15px;
    background: #fff3cd;
    border: 1px solid #ffeaa7;
    border-radius: 6px;
}

.notas-pessoais strong {
    color: #856404;
}

.notas-pessoais p {
    margin: 8px 0;
    font-size: 0.9em;
    line-height: 1.4;
}

.btn-editar-notas {
    background: #ffc107;
    color: #212529;
    border: none;
    padding: 4px 8px;
    border-radius: 4px;
    cursor: pointer;
    font-size: 0.8em;
    margin-top: 8px;
}

.btn-adicionar-notas {
    background: #6c757d;
    color: white;
    border: none;
    padding: 6px 12px;
    border-radius: 4px;
    cursor: pointer;
    font-size: 0.9em;
    margin-top: 10px;
}

.favorito-acoes {
    padding: 0 20px 20px;
}

.dropdown {
    position: relative;
}

.btn-mover {
    background: #28a745;
    color: white;
    border: none;
    padding: 8px 16px;
    border-radius: 4px;
    cursor: pointer;
    width: 100%;
}

.dropdown-menu {
    position: absolute;
    top: 100%;
    left: 0;
    right: 0;
    background: white;
    border: 1px solid #ddd;
    border-radius: 4px;
    box-shadow: 0 4px 15px rgba(0,0,0,0.15);
    z-index: 100;
    display: none;
}

.dropdown-menu.show {
    display: block;
}

.dropdown-menu button {
    display: flex;
    align-items: center;
    gap: 10px;
    width: 100%;
    padding: 10px 15px;
    border: none;
    background: none;
    text-align: left;
    cursor: pointer;
    border-bottom: 1px solid #eee;
}

.dropdown-menu button:hover {
    background: #f8f9fa;
}

.dropdown-menu button:last-child {
    border-bottom: none;
}

.lista-cor-mini {
    width: 12px;
    height: 12px;
    border-radius: 50%;
    flex-shrink: 0;
}

/* Estilos do Modal */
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
    max-width: 500px;
    box-shadow: 0 4px 20px rgba(0,0,0,0.3);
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

.modal-close:hover {
    color: #000;
}

.modal form {
    padding: 25px;
}

.form-group {
    margin-bottom: 20px;
}

.form-group label {
    display: block;
    margin-bottom: 8px;
    font-weight: 500;
    color: #2c3e50;
}

.form-group input[type="text"],
.form-group textarea,
.form-group input[type="color"] {
    width: 100%;
    padding: 10px;
    border: 2px solid #ddd;
    border-radius: 4px;
    font-size: 1em;
}

.form-group input:focus,
.form-group textarea:focus {
    outline: none;
    border-color: #007bff;
}

.cores-predefinidas {
    display: flex;
    gap: 10px;
    margin: 10px 0;
}

.cor-opcao {
    width: 30px;
    height: 30px;
    border: 2px solid transparent;
    border-radius: 50%;
    cursor: pointer;
    transition: border-color 0.3s;
}

.cor-opcao:hover,
.cor-opcao.selecionada {
    border-color: #2c3e50;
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

@media (max-width: 768px) {
    .favoritos-header {
        flex-direction: column;
        gap: 15px;
        text-align: center;
    }
    
    .listas-navegacao {
        flex-direction: column;
    }
    
    .lista-tab {
        min-width: auto;
    }
    
    .favoritos-grid {
        grid-template-columns: 1fr;
    }
    
    .modal-content {
        width: 95%;
        margin: 10% auto;
    }
}
</style>

<script>
// Função para selecionar lista
function selecionarLista(listaId) {
    window.location.href = `meus_favoritos.php?lista=${listaId}`;
}

// Função para abrir modal de criar lista
function abrirModalCriarLista() {
    document.getElementById('modal-titulo').textContent = 'Nova Lista';
    document.getElementById('lista-id').value = '';
    document.getElementById('form-lista').reset();
    document.getElementById('modal-lista').style.display = 'block';
}

// Função para editar lista
function editarLista(listaId) {
    // Buscar dados da lista via AJAX e preencher modal
    fetch(`buscar_lista.php?id=${listaId}`)
        .then(response => response.json())
        .then(data => {
            if (data.sucesso) {
                document.getElementById('modal-titulo').textContent = 'Editar Lista';
                document.getElementById('lista-id').value = data.lista.id;
                document.getElementById('lista-nome').value = data.lista.nome;
                document.getElementById('lista-descricao').value = data.lista.descricao || '';
                document.getElementById('lista-cor').value = data.lista.cor;
                document.getElementById('lista-publica').checked = data.lista.publica;
                document.getElementById('modal-lista').style.display = 'block';
            }
        });
}

// Função para fechar modal
function fecharModal() {
    document.getElementById('modal-lista').style.display = 'none';
}

// Função para excluir lista
function excluirLista(listaId) {
    if (confirm('Tem certeza que deseja excluir esta lista? Os livros serão movidos para "Meus Favoritos".')) {
        fetch('excluir_lista.php', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
            },
            body: JSON.stringify({
                lista_id: listaId
            })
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

// Função para remover favorito
function removerFavorito(livroId, listaId) {
    if (confirm('Tem certeza que deseja remover este livro dos favoritos?')) {
        fetch('remover_favorito.php', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
            },
            body: JSON.stringify({
                livro_id: livroId,
                lista_id: listaId
            })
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

// Função para mover favorito
function moverFavorito(livroId, novaListaId) {
    fetch('mover_favorito.php', {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
        },
        body: JSON.stringify({
            livro_id: livroId,
            nova_lista_id: novaListaId
        })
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

// Função para toggle dropdown
function toggleDropdown(dropdownId) {
    const dropdown = document.getElementById(dropdownId);
    dropdown.classList.toggle('show');
    
    // Fechar outros dropdowns
    document.querySelectorAll('.dropdown-menu').forEach(menu => {
        if (menu.id !== dropdownId) {
            menu.classList.remove('show');
        }
    });
}

// Fechar dropdowns ao clicar fora
document.addEventListener('click', function(event) {
    if (!event.target.matches('.btn-mover')) {
        document.querySelectorAll('.dropdown-menu').forEach(menu => {
            menu.classList.remove('show');
        });
    }
});

// Função para adicionar notas
function adicionarNotas(favoritoId) {
    document.getElementById('favorito-id').value = favoritoId;
    document.getElementById('notas-texto').value = '';
    document.getElementById('modal-notas').style.display = 'block';
}

// Função para editar notas
function editarNotas(favoritoId) {
    // Buscar notas atuais via AJAX
    fetch(`buscar_notas.php?favorito_id=${favoritoId}`)
        .then(response => response.json())
        .then(data => {
            document.getElementById('favorito-id').value = favoritoId;
            document.getElementById('notas-texto').value = data.notas || '';
            document.getElementById('modal-notas').style.display = 'block';
        });
}

// Função para fechar modal de notas
function fecharModalNotas() {
    document.getElementById('modal-notas').style.display = 'none';
}

// Função para copiar link de compartilhamento
function copiarLinkCompartilhamento(listaId) {
    // Gerar link de compartilhamento via AJAX
    fetch('gerar_link_compartilhamento.php', {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
        },
        body: JSON.stringify({
            lista_id: listaId
        })
    })
    .then(response => response.json())
    .then(data => {
        if (data.sucesso) {
            navigator.clipboard.writeText(data.link).then(() => {
                alert('Link copiado para a área de transferência!');
            });
        }
    });
}

// Função para exportar favoritos
function exportarFavoritos() {
    const listaAtual = new URLSearchParams(window.location.search).get('lista') || '';
    window.open(`exportar_favoritos.php?lista=${listaAtual}&formato=pdf`, '_blank');
}

// Event listeners para formulários
document.getElementById('form-lista').addEventListener('submit', function(e) {
    e.preventDefault();
    
    const formData = new FormData(this);
    const isEdit = formData.get('lista_id');
    
    fetch(isEdit ? 'editar_lista.php' : 'criar_lista.php', {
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

document.getElementById('form-notas').addEventListener('submit', function(e) {
    e.preventDefault();
    
    const formData = new FormData(this);
    
    fetch('salvar_notas.php', {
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

// Event listeners para cores predefinidas
document.querySelectorAll('.cor-opcao').forEach(button => {
    button.addEventListener('click', function() {
        const cor = this.dataset.cor;
        document.getElementById('lista-cor').value = cor;
        
        // Atualizar seleção visual
        document.querySelectorAll('.cor-opcao').forEach(btn => btn.classList.remove('selecionada'));
        this.classList.add('selecionada');
    });
});
</script>
```

## 🚀 Próximos Passos

Após implementar o sistema de favoritos:
1. Configure o [Tutorial 4: Gerenciamento de Autores](04-gerenciamento-autores.md)
2. Desenvolva notificações para novos lançamentos de autores favoritos
3. Implemente sistema de recomendações baseado nos favoritos

---

💡 **Dica**: Use as listas de favoritos como base para gerar recomendações personalizadas e descobrir padrões de leitura dos usuários.