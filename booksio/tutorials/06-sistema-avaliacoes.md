# ⭐ Tutorial 6: Sistema de Avaliações

Este tutorial explica como implementar o sistema completo de avaliações e reviews, permitindo que usuários avaliem livros com notas e comentários detalhados.

## 🎯 O que você vai aprender

- Como criar sistema de notas de 1 a 5 estrelas
- Implementar comentários e reviews detalhados
- Calcular médias de avaliações
- Prevenir avaliações duplicadas
- Exibir rankings de livros mais bem avaliados
- Sistema de moderação de comentários

## 📋 Pré-requisitos

- Sistema de usuários configurado e funcionando
- Tabela `avaliacoes` criada no banco de dados
- Livros cadastrados no sistema
- Usuário autenticado para avaliar

## 🗂️ 1. Estrutura da Tabela `avaliacoes`

### Schema da Tabela
```sql
CREATE TABLE avaliacoes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    nota INTEGER CHECK (nota >= 1 AND nota <= 5),
    comentario TEXT,
    data_avaliacao TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(livro_id, usuario_id) -- Um usuário avalia um livro apenas uma vez
);

-- Índices para performance
CREATE INDEX idx_avaliacoes_livro ON avaliacoes(livro_id);
CREATE INDEX idx_avaliacoes_usuario ON avaliacoes(usuario_id);
CREATE INDEX idx_avaliacoes_nota ON avaliacoes(nota);
```

## ⭐ 2. Criar Nova Avaliação

### Função PHP para Avaliar Livro
```php
<?php
function avaliarLivro($pdo, $livro_id, $usuario_id, $nota, $comentario = null) {
    try {
        // Validar dados de entrada
        $validacao = validarAvaliacao($nota, $comentario);
        if (!$validacao['valida']) {
            return ['sucesso' => false, 'erro' => $validacao['erro']];
        }
        
        // Verificar se o livro existe e está ativo
        $stmt = $pdo->prepare("SELECT titulo FROM livros WHERE id = ? AND ativo = true");
        $stmt->execute([$livro_id]);
        $livro = $stmt->fetch();
        
        if (!$livro) {
            return ['sucesso' => false, 'erro' => 'Livro não encontrado'];
        }
        
        // Verificar se o usuário já avaliou este livro
        $stmt = $pdo->prepare("
            SELECT id FROM avaliacoes 
            WHERE livro_id = ? AND usuario_id = ?
        ");
        $stmt->execute([$livro_id, $usuario_id]);
        
        if ($stmt->fetch()) {
            return ['sucesso' => false, 'erro' => 'Você já avaliou este livro. Use a função de editar avaliação.'];
        }
        
        // Inserir nova avaliação
        $stmt = $pdo->prepare("
            INSERT INTO avaliacoes (livro_id, usuario_id, nota, comentario)
            VALUES (?, ?, ?, ?)
            RETURNING id, data_avaliacao
        ");
        
        $stmt->execute([$livro_id, $usuario_id, $nota, $comentario]);
        $avaliacao = $stmt->fetch();
        
        // Buscar dados completos da avaliação
        $avaliacao_completa = buscarAvaliacaoCompleta($pdo, $avaliacao['id']);
        
        return [
            'sucesso' => true,
            'avaliacao' => $avaliacao_completa,
            'mensagem' => 'Avaliação registrada com sucesso!'
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao registrar avaliação: ' . $e->getMessage()];
    }
}

function validarAvaliacao($nota, $comentario) {
    $erros = [];
    
    // Validar nota
    if (!is_numeric($nota) || $nota < 1 || $nota > 5) {
        $erros[] = 'Nota deve ser um número entre 1 e 5';
    }
    
    // Validar comentário se fornecido
    if (!empty($comentario)) {
        if (strlen($comentario) > 2000) {
            $erros[] = 'Comentário muito longo (máximo 2000 caracteres)';
        }
        
        if (strlen($comentario) < 10) {
            $erros[] = 'Comentário muito curto (mínimo 10 caracteres)';
        }
        
        // Verificar palavras ofensivas (implementação básica)
        if (contemPalavrasOfensivas($comentario)) {
            $erros[] = 'Comentário contém conteúdo inadequado';
        }
    }
    
    return [
        'valida' => empty($erros),
        'erro' => implode('; ', $erros)
    ];
}

function contemPalavrasOfensivas($texto) {
    $palavras_proibidas = [
        // Lista básica de palavras ofensivas
        'palavrao1', 'palavrao2', 'spam'
    ];
    
    $texto_lower = strtolower($texto);
    foreach ($palavras_proibidas as $palavra) {
        if (strpos($texto_lower, $palavra) !== false) {
            return true;
        }
    }
    
    return false;
}

function buscarAvaliacaoCompleta($pdo, $avaliacao_id) {
    $stmt = $pdo->prepare("
        SELECT 
            a.id,
            a.nota,
            a.comentario,
            a.data_avaliacao,
            u.nome as usuario_nome,
            l.titulo as livro_titulo,
            l.capa_url as livro_capa
        FROM avaliacoes a
        INNER JOIN usuarios u ON a.usuario_id = u.id
        INNER JOIN livros l ON a.livro_id = l.id
        WHERE a.id = ?
    ");
    
    $stmt->execute([$avaliacao_id]);
    return $stmt->fetch();
}
?>
```

## ✏️ 3. Editar Avaliação Existente

### Código PHP para Edição
```php
<?php
function editarAvaliacao($pdo, $avaliacao_id, $usuario_id, $nova_nota, $novo_comentario = null) {
    try {
        // Verificar se a avaliação existe e pertence ao usuário
        $stmt = $pdo->prepare("
            SELECT a.*, l.titulo as livro_titulo
            FROM avaliacoes a
            INNER JOIN livros l ON a.livro_id = l.id
            WHERE a.id = ? AND a.usuario_id = ?
        ");
        $stmt->execute([$avaliacao_id, $usuario_id]);
        $avaliacao = $stmt->fetch();
        
        if (!$avaliacao) {
            return ['sucesso' => false, 'erro' => 'Avaliação não encontrada ou sem permissão para editar'];
        }
        
        // Validar novos dados
        $validacao = validarAvaliacao($nova_nota, $novo_comentario);
        if (!$validacao['valida']) {
            return ['sucesso' => false, 'erro' => $validacao['erro']];
        }
        
        // Atualizar avaliação
        $stmt = $pdo->prepare("
            UPDATE avaliacoes 
            SET nota = ?, comentario = ?, updated_at = CURRENT_TIMESTAMP
            WHERE id = ?
        ");
        
        $stmt->execute([$nova_nota, $novo_comentario, $avaliacao_id]);
        
        // Buscar dados atualizados
        $avaliacao_atualizada = buscarAvaliacaoCompleta($pdo, $avaliacao_id);
        
        return [
            'sucesso' => true,
            'avaliacao' => $avaliacao_atualizada,
            'mensagem' => 'Avaliação atualizada com sucesso!'
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao atualizar avaliação: ' . $e->getMessage()];
    }
}

function excluirAvaliacao($pdo, $avaliacao_id, $usuario_id) {
    try {
        // Verificar se a avaliação pertence ao usuário
        $stmt = $pdo->prepare("
            SELECT id FROM avaliacoes 
            WHERE id = ? AND usuario_id = ?
        ");
        $stmt->execute([$avaliacao_id, $usuario_id]);
        
        if (!$stmt->fetch()) {
            return ['sucesso' => false, 'erro' => 'Avaliação não encontrada ou sem permissão'];
        }
        
        // Excluir avaliação
        $stmt = $pdo->prepare("DELETE FROM avaliacoes WHERE id = ?");
        $stmt->execute([$avaliacao_id]);
        
        return [
            'sucesso' => true,
            'mensagem' => 'Avaliação removida com sucesso!'
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao excluir avaliação: ' . $e->getMessage()];
    }
}
?>
```

## 📝 4. Formulário HTML de Avaliação

### Formulário Interativo com Estrelas
```html
<!-- avaliar_livro.php -->
<div class="avaliacao-form">
    <h3>Avaliar: <span id="livro-titulo"><?= htmlspecialchars($livro['titulo']) ?></span></h3>
    
    <form method="POST" action="processar_avaliacao.php">
        <input type="hidden" name="livro_id" value="<?= $livro['id'] ?>">
        
        <div class="form-group">
            <label>Sua nota:</label>
            <div class="rating-stars">
                <input type="radio" name="nota" value="1" id="star1">
                <label for="star1" class="star">★</label>
                
                <input type="radio" name="nota" value="2" id="star2">
                <label for="star2" class="star">★</label>
                
                <input type="radio" name="nota" value="3" id="star3">
                <label for="star3" class="star">★</label>
                
                <input type="radio" name="nota" value="4" id="star4">
                <label for="star4" class="star">★</label>
                
                <input type="radio" name="nota" value="5" id="star5">
                <label for="star5" class="star">★</label>
            </div>
            <div class="rating-text"></div>
        </div>
        
        <div class="form-group">
            <label for="comentario">Seu comentário (opcional):</label>
            <textarea 
                id="comentario" 
                name="comentario" 
                rows="5" 
                maxlength="2000"
                placeholder="Compartilhe sua opinião sobre o livro..."></textarea>
            <div class="char-counter">
                <span id="char-count">0</span>/2000 caracteres
            </div>
        </div>
        
        <div class="form-group">
            <label>
                <input type="checkbox" name="spoiler" value="1">
                Meu comentário contém spoilers
            </label>
        </div>
        
        <div class="form-actions">
            <button type="submit" name="action" value="avaliar">Publicar Avaliação</button>
            <button type="button" onclick="limparFormulario()">Limpar</button>
            <a href="detalhes_livro.php?id=<?= $livro['id'] ?>" class="btn-cancelar">Cancelar</a>
        </div>
    </form>
</div>

<style>
.rating-stars {
    display: flex;
    flex-direction: row-reverse;
    justify-content: flex-end;
    margin: 10px 0;
}

.rating-stars input[type="radio"] {
    display: none;
}

.rating-stars .star {
    font-size: 2em;
    color: #ddd;
    cursor: pointer;
    transition: color 0.2s;
    padding: 0 2px;
}

.rating-stars .star:hover,
.rating-stars .star:hover ~ .star,
.rating-stars input[type="radio"]:checked ~ .star {
    color: #ffd700;
}

.rating-text {
    margin-top: 5px;
    font-style: italic;
    color: #666;
}

.char-counter {
    text-align: right;
    font-size: 0.9em;
    color: #666;
    margin-top: 5px;
}

.avaliacao-form {
    background: #f9f9f9;
    padding: 20px;
    border-radius: 8px;
    margin: 20px 0;
}
</style>

<script>
const ratingTexts = {
    1: "Não gostei",
    2: "Não recomendo",
    3: "Ok, é razoável",
    4: "Gostei, recomendo",
    5: "Excelente, super recomendo!"
};

// Atualizar texto da avaliação
document.querySelectorAll('input[name="nota"]').forEach(radio => {
    radio.addEventListener('change', function() {
        const ratingText = document.querySelector('.rating-text');
        ratingText.textContent = ratingTexts[this.value];
    });
});

// Contador de caracteres
const textarea = document.getElementById('comentario');
const charCount = document.getElementById('char-count');

textarea.addEventListener('input', function() {
    const count = this.value.length;
    charCount.textContent = count;
    
    if (count > 1900) {
        charCount.style.color = '#e74c3c';
    } else if (count > 1500) {
        charCount.style.color = '#f39c12';
    } else {
        charCount.style.color = '#666';
    }
});

function limparFormulario() {
    document.querySelectorAll('input[name="nota"]').forEach(radio => {
        radio.checked = false;
    });
    document.getElementById('comentario').value = '';
    document.querySelector('.rating-text').textContent = '';
    charCount.textContent = '0';
    charCount.style.color = '#666';
}

// Validação antes do envio
document.querySelector('form').addEventListener('submit', function(e) {
    const notaSelecionada = document.querySelector('input[name="nota"]:checked');
    
    if (!notaSelecionada) {
        e.preventDefault();
        alert('Por favor, selecione uma nota de 1 a 5 estrelas.');
        return false;
    }
    
    const comentario = document.getElementById('comentario').value.trim();
    if (comentario && comentario.length < 10) {
        e.preventDefault();
        alert('Se você vai deixar um comentário, escreva pelo menos 10 caracteres.');
        return false;
    }
});
</script>
```

## 📊 5. Exibir Avaliações e Médias

### Código PHP para Buscar Avaliações de um Livro
```php
<?php
function buscarAvaliacoesLivro($pdo, $livro_id, $limite = 10, $offset = 0, $ordenacao = 'recente') {
    // Definir ordenação
    switch ($ordenacao) {
        case 'antigas':
            $order_by = 'a.data_avaliacao ASC';
            break;
        case 'melhor_nota':
            $order_by = 'a.nota DESC, a.data_avaliacao DESC';
            break;
        case 'pior_nota':
            $order_by = 'a.nota ASC, a.data_avaliacao DESC';
            break;
        default: // recente
            $order_by = 'a.data_avaliacao DESC';
    }
    
    $stmt = $pdo->prepare("
        SELECT 
            a.id,
            a.nota,
            a.comentario,
            a.data_avaliacao,
            u.nome as usuario_nome,
            -- Verificar se é avaliação verificada (usuário leu o livro)
            CASE 
                WHEN l.status = 'Lido' THEN true
                ELSE false
            END as avaliacao_verificada
        FROM avaliacoes a
        INNER JOIN usuarios u ON a.usuario_id = u.id
        LEFT JOIN leituras l ON a.livro_id = l.livro_id AND a.usuario_id = l.usuario_id
        WHERE a.livro_id = ?
        ORDER BY {$order_by}
        LIMIT ? OFFSET ?
    ");
    
    $stmt->execute([$livro_id, $limite, $offset]);
    return $stmt->fetchAll();
}

function calcularEstatisticasAvaliacoes($pdo, $livro_id) {
    $stmt = $pdo->prepare("
        SELECT 
            COUNT(*) as total_avaliacoes,
            ROUND(AVG(nota), 2) as media_nota,
            COUNT(CASE WHEN nota = 5 THEN 1 END) as nota_5,
            COUNT(CASE WHEN nota = 4 THEN 1 END) as nota_4,
            COUNT(CASE WHEN nota = 3 THEN 1 END) as nota_3,
            COUNT(CASE WHEN nota = 2 THEN 1 END) as nota_2,
            COUNT(CASE WHEN nota = 1 THEN 1 END) as nota_1,
            COUNT(CASE WHEN comentario IS NOT NULL AND comentario != '' THEN 1 END) as com_comentario
        FROM avaliacoes 
        WHERE livro_id = ?
    ");
    
    $stmt->execute([$livro_id]);
    $stats = $stmt->fetch();
    
    // Calcular porcentagens para o gráfico
    if ($stats['total_avaliacoes'] > 0) {
        for ($i = 1; $i <= 5; $i++) {
            $stats["porcentagem_$i"] = round(($stats["nota_$i"] / $stats['total_avaliacoes']) * 100, 1);
        }
    }
    
    return $stats;
}

function verificarAvaliacaoUsuario($pdo, $livro_id, $usuario_id) {
    $stmt = $pdo->prepare("
        SELECT id, nota, comentario, data_avaliacao
        FROM avaliacoes 
        WHERE livro_id = ? AND usuario_id = ?
    ");
    
    $stmt->execute([$livro_id, $usuario_id]);
    return $stmt->fetch();
}
?>
```

### HTML para Exibir Avaliações
```html
<!-- detalhes_livro.php - Seção de avaliações -->
<div class="avaliacoes-section">
    <div class="avaliacoes-header">
        <h3>Avaliações dos Leitores</h3>
        
        <?php $stats = calcularEstatisticasAvaliacoes($pdo, $livro['id']); ?>
        
        <div class="avaliacoes-resumo">
            <div class="media-geral">
                <div class="nota-media">
                    <?= $stats['media_nota'] ?? 0 ?>
                    <div class="estrelas">
                        <?php for ($i = 1; $i <= 5; $i++): ?>
                            <span class="estrela <?= $i <= round($stats['media_nota'] ?? 0) ? 'ativa' : '' ?>">★</span>
                        <?php endfor; ?>
                    </div>
                </div>
                <div class="total-avaliacoes">
                    <?= $stats['total_avaliacoes'] ?? 0 ?> avaliações
                </div>
            </div>
            
            <div class="distribuicao-notas">
                <?php for ($i = 5; $i >= 1; $i--): ?>
                <div class="nota-linha">
                    <span class="nota-numero"><?= $i ?> ★</span>
                    <div class="barra-progresso">
                        <div class="progresso" style="width: <?= $stats["porcentagem_$i"] ?? 0 ?>%"></div>
                    </div>
                    <span class="quantidade"><?= $stats["nota_$i"] ?? 0 ?></span>
                </div>
                <?php endfor; ?>
            </div>
        </div>
        
        <!-- Botão para avaliar -->
        <?php if (isset($usuario_logado)): ?>
            <?php $minha_avaliacao = verificarAvaliacaoUsuario($pdo, $livro['id'], $usuario_logado['id']); ?>
            
            <?php if ($minha_avaliacao): ?>
                <div class="minha-avaliacao">
                    <h4>Sua Avaliação:</h4>
                    <div class="avaliacao-existente">
                        <div class="nota-usuario">
                            <?php for ($i = 1; $i <= 5; $i++): ?>
                                <span class="estrela <?= $i <= $minha_avaliacao['nota'] ? 'ativa' : '' ?>">★</span>
                            <?php endfor; ?>
                        </div>
                        <?php if ($minha_avaliacao['comentario']): ?>
                            <p class="comentario-usuario"><?= nl2br(htmlspecialchars($minha_avaliacao['comentario'])) ?></p>
                        <?php endif; ?>
                        <div class="acoes-avaliacao">
                            <a href="editar_avaliacao.php?id=<?= $minha_avaliacao['id'] ?>" class="btn-editar">Editar</a>
                            <a href="excluir_avaliacao.php?id=<?= $minha_avaliacao['id'] ?>" class="btn-excluir" onclick="return confirm('Tem certeza?')">Remover</a>
                        </div>
                    </div>
                </div>
            <?php else: ?>
                <a href="avaliar_livro.php?id=<?= $livro['id'] ?>" class="btn-avaliar">Avaliar este livro</a>
            <?php endif; ?>
        <?php else: ?>
            <p><a href="login.php">Faça login</a> para avaliar este livro.</p>
        <?php endif; ?>
    </div>
    
    <!-- Filtros de avaliações -->
    <div class="avaliacoes-filtros">
        <label>Ordenar por:</label>
        <select onchange="filtrarAvaliacoes(this.value)">
            <option value="recente">Mais recentes</option>
            <option value="antigas">Mais antigas</option>
            <option value="melhor_nota">Melhor nota</option>
            <option value="pior_nota">Pior nota</option>
        </select>
    </div>
    
    <!-- Lista de avaliações -->
    <div class="avaliacoes-lista" id="avaliacoes-container">
        <?php 
        $avaliacoes = buscarAvaliacoesLivro($pdo, $livro['id'], 10, 0);
        foreach ($avaliacoes as $avaliacao):
        ?>
        <div class="avaliacao-item">
            <div class="avaliacao-header">
                <div class="usuario-info">
                    <strong><?= htmlspecialchars($avaliacao['usuario_nome']) ?></strong>
                    <?php if ($avaliacao['avaliacao_verificada']): ?>
                        <span class="badge-verificado" title="Usuário marcou como lido">✓ Verificado</span>
                    <?php endif; ?>
                </div>
                
                <div class="avaliacao-meta">
                    <div class="nota-avaliacao">
                        <?php for ($i = 1; $i <= 5; $i++): ?>
                            <span class="estrela <?= $i <= $avaliacao['nota'] ? 'ativa' : '' ?>">★</span>
                        <?php endfor; ?>
                    </div>
                    <div class="data-avaliacao">
                        <?= date('d/m/Y', strtotime($avaliacao['data_avaliacao'])) ?>
                    </div>
                </div>
            </div>
            
            <?php if ($avaliacao['comentario']): ?>
                <div class="comentario-avaliacao">
                    <?= nl2br(htmlspecialchars($avaliacao['comentario'])) ?>
                </div>
            <?php endif; ?>
            
            <div class="avaliacao-acoes">
                <button class="btn-util" onclick="marcarUtil(<?= $avaliacao['id'] ?>)">
                    👍 Útil
                </button>
                <button class="btn-relatar" onclick="relatarAvaliacao(<?= $avaliacao['id'] ?>)">
                    ⚠️ Relatar
                </button>
            </div>
        </div>
        <?php endforeach; ?>
    </div>
    
    <!-- Paginação -->
    <?php if ($stats['total_avaliacoes'] > 10): ?>
    <div class="paginacao">
        <button onclick="carregarMaisAvaliacoes()">Carregar mais avaliações</button>
    </div>
    <?php endif; ?>
</div>

<style>
.avaliacoes-section {
    margin-top: 30px;
    padding: 20px;
    background: #f9f9f9;
    border-radius: 8px;
}

.avaliacoes-resumo {
    display: flex;
    gap: 30px;
    margin: 20px 0;
    padding: 20px;
    background: white;
    border-radius: 8px;
}

.media-geral {
    text-align: center;
}

.nota-media {
    font-size: 2.5em;
    font-weight: bold;
    color: #2c3e50;
}

.estrelas .estrela.ativa {
    color: #ffd700;
}

.distribuicao-notas {
    flex: 1;
}

.nota-linha {
    display: flex;
    align-items: center;
    gap: 10px;
    margin: 5px 0;
}

.barra-progresso {
    flex: 1;
    height: 8px;
    background: #ddd;
    border-radius: 4px;
    overflow: hidden;
}

.progresso {
    height: 100%;
    background: #ffd700;
    transition: width 0.3s ease;
}

.avaliacao-item {
    background: white;
    margin: 15px 0;
    padding: 20px;
    border-radius: 8px;
    box-shadow: 0 2px 5px rgba(0,0,0,0.1);
}

.avaliacao-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 10px;
}

.badge-verificado {
    background: #27ae60;
    color: white;
    padding: 2px 8px;
    border-radius: 12px;
    font-size: 0.8em;
    margin-left: 10px;
}

.comentario-avaliacao {
    margin: 15px 0;
    line-height: 1.6;
    color: #2c3e50;
}

.avaliacao-acoes {
    display: flex;
    gap: 10px;
    margin-top: 15px;
    padding-top: 15px;
    border-top: 1px solid #eee;
}

.btn-util, .btn-relatar {
    background: none;
    border: 1px solid #ddd;
    padding: 5px 10px;
    border-radius: 4px;
    cursor: pointer;
    font-size: 0.9em;
}

.btn-util:hover {
    background: #e8f5e8;
    border-color: #27ae60;
}

.btn-relatar:hover {
    background: #fdf2f2;
    border-color: #e74c3c;
}
</style>

<script>
function filtrarAvaliacoes(ordenacao) {
    // Implementar filtro via AJAX
    const container = document.getElementById('avaliacoes-container');
    
    fetch(`buscar_avaliacoes.php?livro_id=<?= $livro['id'] ?>&ordem=${ordenacao}`)
        .then(response => response.json())
        .then(data => {
            container.innerHTML = data.html;
        })
        .catch(error => console.error('Erro:', error));
}

function marcarUtil(avaliacaoId) {
    // Implementar sistema de útil via AJAX
    fetch('marcar_util.php', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ avaliacao_id: avaliacaoId })
    })
    .then(response => response.json())
    .then(data => {
        if (data.sucesso) {
            alert('Marcado como útil!');
        }
    });
}

function relatarAvaliacao(avaliacaoId) {
    const motivo = prompt('Motivo da denúncia:');
    if (motivo) {
        // Implementar sistema de denúncia
        fetch('relatar_avaliacao.php', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ 
                avaliacao_id: avaliacaoId, 
                motivo: motivo 
            })
        })
        .then(response => response.json())
        .then(data => {
            alert(data.mensagem);
        });
    }
}
</script>
```

## 📈 6. Rankings e Top Listas

### Livros Mais Bem Avaliados
```php
<?php
function buscarTopLivrosAvaliados($pdo, $limite = 10, $minimo_avaliacoes = 3) {
    $stmt = $pdo->prepare("
        SELECT 
            l.id,
            l.titulo,
            l.capa_url,
            c.nome as categoria_nome,
            ROUND(AVG(a.nota), 2) as media_avaliacoes,
            COUNT(a.id) as total_avaliacoes,
            STRING_AGG(DISTINCT au.nome, ', ') as autores
        FROM livros l
        INNER JOIN avaliacoes a ON l.id = a.livro_id
        LEFT JOIN categorias c ON l.categoria_id = c.id
        LEFT JOIN livros_autores la ON l.id = la.livro_id
        LEFT JOIN autores au ON la.autor_id = au.id
        WHERE l.ativo = true
        GROUP BY l.id, l.titulo, l.capa_url, c.nome
        HAVING COUNT(a.id) >= ?
        ORDER BY AVG(a.nota) DESC, COUNT(a.id) DESC
        LIMIT ?
    ");
    
    $stmt->execute([$minimo_avaliacoes, $limite]);
    return $stmt->fetchAll();
}

function buscarLivrosTendencia($pdo, $dias = 30, $limite = 10) {
    $stmt = $pdo->prepare("
        SELECT 
            l.id,
            l.titulo,
            l.capa_url,
            COUNT(a.id) as avaliacoes_recentes,
            ROUND(AVG(a.nota), 2) as media_recente
        FROM livros l
        INNER JOIN avaliacoes a ON l.id = a.livro_id
        WHERE l.ativo = true
          AND a.data_avaliacao >= CURRENT_DATE - INTERVAL ? DAY
        GROUP BY l.id, l.titulo, l.capa_url
        HAVING COUNT(a.id) >= 2
        ORDER BY COUNT(a.id) DESC, AVG(a.nota) DESC
        LIMIT ?
    ");
    
    $stmt->execute([$dias, $limite]);
    return $stmt->fetchAll();
}
?>
```

## 📊 7. Consultas para Relatórios

### Estatísticas de Avaliações
```sql
-- Distribuição geral de notas
SELECT 
    nota,
    COUNT(*) as quantidade,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM avaliacoes), 2) as porcentagem
FROM avaliacoes
GROUP BY nota
ORDER BY nota DESC;

-- Usuários mais ativos nas avaliações
SELECT 
    u.nome,
    COUNT(a.id) as total_avaliacoes,
    ROUND(AVG(a.nota), 2) as media_notas_dadas,
    COUNT(CASE WHEN a.comentario IS NOT NULL THEN 1 END) as com_comentario
FROM usuarios u
INNER JOIN avaliacoes a ON u.id = a.usuario_id
GROUP BY u.id, u.nome
ORDER BY total_avaliacoes DESC
LIMIT 10;

-- Livros com mais divergência de opiniões
SELECT 
    l.titulo,
    COUNT(a.id) as total_avaliacoes,
    ROUND(AVG(a.nota), 2) as media_nota,
    ROUND(STDDEV(a.nota), 2) as desvio_padrao
FROM livros l
INNER JOIN avaliacoes a ON l.id = a.livro_id
WHERE l.ativo = true
GROUP BY l.id, l.titulo
HAVING COUNT(a.id) >= 5
ORDER BY STDDEV(a.nota) DESC
LIMIT 10;
```

## 🚀 Próximos Passos

Após implementar o sistema de avaliações:
1. Configure o [Tutorial 7: Controle de Leituras](07-controle-leituras.md)
2. Implemente o [Tutorial 10: Sistema de Recomendações](10-sistema-recomendacoes.md)
3. Desenvolva recursos de moderação e denúncias

---

💡 **Dica**: Mantenha as avaliações moderadas e implemente sistemas anti-spam para manter a qualidade do conteúdo.