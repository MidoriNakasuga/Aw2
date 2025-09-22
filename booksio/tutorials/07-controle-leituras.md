# 📖 Tutorial 7: Controle de Leituras e Progresso

Este tutorial explica como implementar o sistema completo de acompanhamento de leituras, permitindo que usuários controlem seu progresso, definam status de leitura e mantenham anotações pessoais.

## 🎯 O que você vai aprender

- Como gerenciar status de leitura (lendo, lido, abandonado, etc.)
- Controlar progresso de leitura em porcentagem
- Adicionar anotações pessoais sobre os livros
- Acompanhar datas de início e fim de leitura
- Gerar estatísticas de leitura personalizadas
- Sistema de metas de leitura

## 📋 Pré-requisitos

- Sistema de usuários funcionando
- Tabela `leituras` criada no banco de dados
- Livros cadastrados no sistema
- Usuário autenticado

## 🗂️ 1. Estrutura da Tabela `leituras`

### Schema da Tabela
```sql
CREATE TABLE leituras (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    status VARCHAR(20) DEFAULT 'Não lido' CHECK (status IN ('Não lido', 'Lendo', 'Lido', 'Abandonado', 'Para ler')),
    data_inicio DATE,
    data_fim DATE,
    progresso INTEGER DEFAULT 0 CHECK (progresso >= 0 AND progresso <= 100),
    notas_pessoais TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(usuario_id, livro_id)
);

-- Índices para performance
CREATE INDEX idx_leituras_usuario ON leituras(usuario_id);
CREATE INDEX idx_leituras_status ON leituras(status);
CREATE INDEX idx_leituras_progresso ON leituras(progresso);
```

## 📚 2. Adicionar Livro à Lista de Leitura

### Função PHP para Iniciar Acompanhamento
```php
<?php
function adicionarLivroLeitura($pdo, $usuario_id, $livro_id, $status = 'Para ler') {
    try {
        // Verificar se o livro existe
        $stmt = $pdo->prepare("
            SELECT id, titulo, numero_paginas 
            FROM livros 
            WHERE id = ? AND ativo = true
        ");
        $stmt->execute([$livro_id]);
        $livro = $stmt->fetch();
        
        if (!$livro) {
            return ['sucesso' => false, 'erro' => 'Livro não encontrado'];
        }
        
        // Verificar se já existe acompanhamento
        $stmt = $pdo->prepare("
            SELECT id, status FROM leituras 
            WHERE usuario_id = ? AND livro_id = ?
        ");
        $stmt->execute([$usuario_id, $livro_id]);
        $leitura_existente = $stmt->fetch();
        
        if ($leitura_existente) {
            return [
                'sucesso' => false, 
                'erro' => 'Livro já está na sua lista com status: ' . $leitura_existente['status']
            ];
        }
        
        // Adicionar à lista de leitura
        $data_inicio = ($status === 'Lendo') ? 'CURRENT_DATE' : 'NULL';
        $progresso_inicial = ($status === 'Lido') ? 100 : 0;
        
        $stmt = $pdo->prepare("
            INSERT INTO leituras (usuario_id, livro_id, status, data_inicio, progresso)
            VALUES (?, ?, ?, $data_inicio, ?)
            RETURNING id, created_at
        ");
        
        $stmt->execute([$usuario_id, $livro_id, $status, $progresso_inicial]);
        $leitura = $stmt->fetch();
        
        // Se marcou como lido, definir data de fim
        if ($status === 'Lido') {
            $stmt = $pdo->prepare("
                UPDATE leituras 
                SET data_fim = CURRENT_DATE 
                WHERE id = ?
            ");
            $stmt->execute([$leitura['id']]);
        }
        
        return [
            'sucesso' => true,
            'leitura_id' => $leitura['id'],
            'mensagem' => "Livro '{$livro['titulo']}' adicionado à sua lista com status: $status"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao adicionar livro: ' . $e->getMessage()];
    }
}

function atualizarStatusLeitura($pdo, $usuario_id, $livro_id, $novo_status, $progresso = null) {
    try {
        // Buscar leitura existente
        $stmt = $pdo->prepare("
            SELECT id, status, progresso, data_inicio 
            FROM leituras 
            WHERE usuario_id = ? AND livro_id = ?
        ");
        $stmt->execute([$usuario_id, $livro_id]);
        $leitura = $stmt->fetch();
        
        if (!$leitura) {
            // Se não existe, criar nova entrada
            return adicionarLivroLeitura($pdo, $usuario_id, $livro_id, $novo_status);
        }
        
        // Validar transição de status
        $transicoes_validas = validarTransicaoStatus($leitura['status'], $novo_status);
        if (!$transicoes_validas['valida']) {
            return ['sucesso' => false, 'erro' => $transicoes_validas['erro']];
        }
        
        // Preparar dados para atualização
        $dados_atualizacao = ['status' => $novo_status];
        
        // Definir progresso baseado no status
        if ($progresso !== null) {
            $dados_atualizacao['progresso'] = max(0, min(100, $progresso));
        } else {
            switch ($novo_status) {
                case 'Não lido':
                case 'Para ler':
                    $dados_atualizacao['progresso'] = 0;
                    break;
                case 'Lido':
                    $dados_atualizacao['progresso'] = 100;
                    break;
            }
        }
        
        // Gerenciar datas
        switch ($novo_status) {
            case 'Lendo':
                if (!$leitura['data_inicio']) {
                    $dados_atualizacao['data_inicio'] = date('Y-m-d');
                }
                $dados_atualizacao['data_fim'] = null;
                break;
                
            case 'Lido':
                if (!$leitura['data_inicio']) {
                    $dados_atualizacao['data_inicio'] = date('Y-m-d');
                }
                $dados_atualizacao['data_fim'] = date('Y-m-d');
                break;
                
            case 'Abandonado':
                $dados_atualizacao['data_fim'] = date('Y-m-d');
                break;
                
            case 'Não lido':
            case 'Para ler':
                $dados_atualizacao['data_inicio'] = null;
                $dados_atualizacao['data_fim'] = null;
                break;
        }
        
        // Construir e executar query de atualização
        $campos_update = [];
        $valores = [];
        
        foreach ($dados_atualizacao as $campo => $valor) {
            $campos_update[] = "$campo = ?";
            $valores[] = $valor;
        }
        
        $valores[] = $leitura['id'];
        
        $stmt = $pdo->prepare("
            UPDATE leituras 
            SET " . implode(', ', $campos_update) . ", updated_at = CURRENT_TIMESTAMP
            WHERE id = ?
        ");
        
        $stmt->execute($valores);
        
        return [
            'sucesso' => true,
            'mensagem' => "Status atualizado para: $novo_status"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao atualizar status: ' . $e->getMessage()];
    }
}

function validarTransicaoStatus($status_atual, $novo_status) {
    // Transições sempre permitidas
    $transicoes_livres = [
        'Para ler' => ['Lendo', 'Lido', 'Abandonado', 'Não lido'],
        'Não lido' => ['Para ler', 'Lendo', 'Lido'],
        'Lendo' => ['Lido', 'Abandonado', 'Para ler'],
        'Lido' => ['Lendo'], // Pode querer reler
        'Abandonado' => ['Para ler', 'Lendo', 'Lido']
    ];
    
    if (!isset($transicoes_livres[$status_atual])) {
        return ['valida' => false, 'erro' => 'Status atual inválido'];
    }
    
    if (!in_array($novo_status, $transicoes_livres[$status_atual])) {
        return [
            'valida' => false, 
            'erro' => "Não é possível mudar de '$status_atual' para '$novo_status'"
        ];
    }
    
    return ['valida' => true];
}
?>
```

## 📊 3. Atualizar Progresso de Leitura

### Função PHP para Controle de Progresso
```php
<?php
function atualizarProgressoLeitura($pdo, $usuario_id, $livro_id, $progresso, $notas = null) {
    try {
        // Validar progresso
        $progresso = max(0, min(100, intval($progresso)));
        
        // Buscar leitura existente
        $stmt = $pdo->prepare("
            SELECT l.id, l.status, l.progresso, l.data_inicio,
                   li.titulo, li.numero_paginas
            FROM leituras l
            INNER JOIN livros li ON l.livro_id = li.id
            WHERE l.usuario_id = ? AND l.livro_id = ?
        ");
        $stmt->execute([$usuario_id, $livro_id]);
        $leitura = $stmt->fetch();
        
        if (!$leitura) {
            // Criar nova leitura se não existe
            $resultado_criacao = adicionarLivroLeitura($pdo, $usuario_id, $livro_id, 'Lendo');
            if (!$resultado_criacao['sucesso']) {
                return $resultado_criacao;
            }
        }
        
        // Determinar novo status baseado no progresso
        $novo_status = determinarStatusPorProgresso($progresso, $leitura['status'] ?? 'Para ler');
        
        // Preparar dados para atualização
        $dados_atualizacao = [
            'progresso' => $progresso,
            'status' => $novo_status,
            'updated_at' => 'CURRENT_TIMESTAMP'
        ];
        
        // Gerenciar datas
        if ($novo_status === 'Lendo' && (!$leitura || !$leitura['data_inicio'])) {
            $dados_atualizacao['data_inicio'] = date('Y-m-d');
        }
        
        if ($progresso === 100) {
            $dados_atualizacao['data_fim'] = date('Y-m-d');
        } elseif ($progresso < 100) {
            $dados_atualizacao['data_fim'] = null;
        }
        
        // Atualizar notas se fornecidas
        if ($notas !== null) {
            $dados_atualizacao['notas_pessoais'] = $notas;
        }
        
        // Construir query
        $campos_update = [];
        $valores = [];
        
        foreach ($dados_atualizacao as $campo => $valor) {
            if ($campo === 'updated_at') {
                $campos_update[] = "$campo = CURRENT_TIMESTAMP";
            } else {
                $campos_update[] = "$campo = ?";
                $valores[] = $valor;
            }
        }
        
        $valores[] = $leitura ? $leitura['id'] : $resultado_criacao['leitura_id'];
        
        $stmt = $pdo->prepare("
            UPDATE leituras 
            SET " . implode(', ', $campos_update) . "
            WHERE id = ?
        ");
        
        $stmt->execute($valores);
        
        // Calcular páginas lidas
        $paginas_lidas = 0;
        if (isset($leitura['numero_paginas']) && $leitura['numero_paginas'] > 0) {
            $paginas_lidas = round(($progresso / 100) * $leitura['numero_paginas']);
        }
        
        return [
            'sucesso' => true,
            'progresso' => $progresso,
            'status' => $novo_status,
            'paginas_lidas' => $paginas_lidas,
            'mensagem' => "Progresso atualizado para {$progresso}%"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao atualizar progresso: ' . $e->getMessage()];
    }
}

function determinarStatusPorProgresso($progresso, $status_atual) {
    if ($progresso === 0 && in_array($status_atual, ['Para ler', 'Não lido'])) {
        return $status_atual;
    } elseif ($progresso > 0 && $progresso < 100) {
        return 'Lendo';
    } elseif ($progresso === 100) {
        return 'Lido';
    }
    
    return 'Lendo';
}

function adicionarNotasPessoais($pdo, $usuario_id, $livro_id, $notas) {
    try {
        $stmt = $pdo->prepare("
            UPDATE leituras 
            SET notas_pessoais = ?, updated_at = CURRENT_TIMESTAMP
            WHERE usuario_id = ? AND livro_id = ?
        ");
        
        $stmt->execute([$notas, $usuario_id, $livro_id]);
        
        if ($stmt->rowCount() > 0) {
            return ['sucesso' => true, 'mensagem' => 'Notas atualizadas com sucesso'];
        } else {
            return ['sucesso' => false, 'erro' => 'Leitura não encontrada'];
        }
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao salvar notas: ' . $e->getMessage()];
    }
}
?>
```

## 📱 4. Interface de Controle de Leitura

### Formulário HTML para Progresso
```html
<!-- controle_leitura.php -->
<div class="controle-leitura">
    <h3>Acompanhar Leitura: <?= htmlspecialchars($livro['titulo']) ?></h3>
    
    <?php $leitura = buscarLeituraUsuario($pdo, $usuario_logado['id'], $livro['id']); ?>
    
    <form method="POST" action="atualizar_leitura.php" id="form-leitura">
        <input type="hidden" name="livro_id" value="<?= $livro['id'] ?>">
        
        <!-- Status de Leitura -->
        <div class="form-group">
            <label>Status da Leitura:</label>
            <div class="status-options">
                <?php 
                $status_opcoes = ['Para ler', 'Lendo', 'Lido', 'Abandonado', 'Não lido'];
                $status_atual = $leitura['status'] ?? 'Para ler';
                
                foreach ($status_opcoes as $status):
                ?>
                <label class="status-option">
                    <input type="radio" name="status" value="<?= $status ?>" 
                           <?= $status === $status_atual ? 'checked' : '' ?>
                           onchange="atualizarFormularioPorStatus(this.value)">
                    <span class="status-badge status-<?= strtolower(str_replace(' ', '-', $status)) ?>">
                        <?= $status ?>
                    </span>
                </label>
                <?php endforeach; ?>
            </div>
        </div>
        
        <!-- Progresso de Leitura -->
        <div class="form-group" id="grupo-progresso">
            <label for="progresso">Progresso da Leitura:</label>
            <div class="progresso-container">
                <input type="range" 
                       id="progresso" 
                       name="progresso" 
                       min="0" 
                       max="100" 
                       value="<?= $leitura['progresso'] ?? 0 ?>"
                       oninput="atualizarDisplayProgresso(this.value)">
                
                <div class="progresso-info">
                    <span class="progresso-porcentagem">
                        <span id="valor-progresso"><?= $leitura['progresso'] ?? 0 ?></span>%
                    </span>
                    
                    <?php if ($livro['numero_paginas']): ?>
                    <span class="progresso-paginas">
                        (<span id="paginas-lidas">
                            <?= round(($leitura['progresso'] ?? 0) * $livro['numero_paginas'] / 100) ?>
                        </span> de <?= $livro['numero_paginas'] ?> páginas)
                    </span>
                    <?php endif; ?>
                </div>
            </div>
            
            <!-- Barra de progresso visual -->
            <div class="barra-progresso-visual">
                <div class="progresso-fill" 
                     id="barra-fill" 
                     style="width: <?= $leitura['progresso'] ?? 0 ?>%"></div>
            </div>
        </div>
        
        <!-- Datas de Leitura -->
        <div class="form-row" id="grupo-datas">
            <div class="form-group">
                <label for="data_inicio">Data de Início:</label>
                <input type="date" 
                       id="data_inicio" 
                       name="data_inicio" 
                       value="<?= $leitura['data_inicio'] ?? '' ?>">
            </div>
            
            <div class="form-group">
                <label for="data_fim">Data de Término:</label>
                <input type="date" 
                       id="data_fim" 
                       name="data_fim" 
                       value="<?= $leitura['data_fim'] ?? '' ?>"
                       <?= ($leitura['status'] ?? '') !== 'Lido' ? 'disabled' : '' ?>>
            </div>
        </div>
        
        <!-- Notas Pessoais -->
        <div class="form-group">
            <label for="notas_pessoais">Notas Pessoais:</label>
            <textarea id="notas_pessoais" 
                      name="notas_pessoais" 
                      rows="5" 
                      maxlength="2000"
                      placeholder="Suas reflexões, citações favoritas, impressões sobre o livro..."><?= htmlspecialchars($leitura['notas_pessoais'] ?? '') ?></textarea>
            <div class="char-counter">
                <span id="char-count"><?= strlen($leitura['notas_pessoais'] ?? '') ?></span>/2000
            </div>
        </div>
        
        <!-- Estatísticas Rápidas -->
        <?php if ($leitura && $leitura['data_inicio']): ?>
        <div class="estatisticas-leitura">
            <h4>Estatísticas:</h4>
            <div class="stats-grid">
                <?php if ($leitura['data_inicio'] && $leitura['data_fim']): ?>
                <div class="stat-item">
                    <span class="stat-label">Tempo de leitura:</span>
                    <span class="stat-value">
                        <?php
                        $inicio = new DateTime($leitura['data_inicio']);
                        $fim = new DateTime($leitura['data_fim']);
                        $diff = $inicio->diff($fim);
                        echo $diff->days . ' dias';
                        ?>
                    </span>
                </div>
                <?php endif; ?>
                
                <?php if ($livro['numero_paginas'] && $leitura['progresso'] > 0): ?>
                <div class="stat-item">
                    <span class="stat-label">Páginas restantes:</span>
                    <span class="stat-value">
                        <?= $livro['numero_paginas'] - round($leitura['progresso'] * $livro['numero_paginas'] / 100) ?>
                    </span>
                </div>
                <?php endif; ?>
                
                <?php if ($leitura['data_inicio'] && $leitura['progresso'] > 0): ?>
                <div class="stat-item">
                    <span class="stat-label">Ritmo médio:</span>
                    <span class="stat-value" id="ritmo-medio">Calculando...</span>
                </div>
                <?php endif; ?>
            </div>
        </div>
        <?php endif; ?>
        
        <!-- Botões de Ação -->
        <div class="form-actions">
            <button type="submit" name="action" value="atualizar" class="btn-primary">
                Atualizar Progresso
            </button>
            <button type="submit" name="action" value="remover" class="btn-danger"
                    onclick="return confirm('Tem certeza que deseja remover este livro da sua lista?')">
                Remover da Lista
            </button>
            <a href="detalhes_livro.php?id=<?= $livro['id'] ?>" class="btn-secondary">
                Voltar ao Livro
            </a>
        </div>
    </form>
</div>

<style>
.controle-leitura {
    max-width: 800px;
    margin: 0 auto;
    padding: 20px;
    background: white;
    border-radius: 8px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
}

.status-options {
    display: flex;
    gap: 10px;
    flex-wrap: wrap;
    margin: 10px 0;
}

.status-option {
    cursor: pointer;
}

.status-option input[type="radio"] {
    display: none;
}

.status-badge {
    display: inline-block;
    padding: 8px 16px;
    border-radius: 20px;
    border: 2px solid #ddd;
    transition: all 0.3s ease;
    font-size: 0.9em;
}

.status-option input:checked + .status-badge {
    border-color: #007bff;
    background: #007bff;
    color: white;
}

.status-para-ler { border-color: #6c757d; }
.status-option input:checked + .status-para-ler { background: #6c757d; }

.status-lendo { border-color: #28a745; }
.status-option input:checked + .status-lendo { background: #28a745; }

.status-lido { border-color: #17a2b8; }
.status-option input:checked + .status-lido { background: #17a2b8; }

.status-abandonado { border-color: #dc3545; }
.status-option input:checked + .status-abandonado { background: #dc3545; }

.status-nao-lido { border-color: #ffc107; }
.status-option input:checked + .status-nao-lido { background: #ffc107; color: black; }

.progresso-container {
    margin: 15px 0;
}

.progresso-info {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin: 10px 0;
}

.progresso-porcentagem {
    font-size: 1.2em;
    font-weight: bold;
    color: #007bff;
}

.barra-progresso-visual {
    width: 100%;
    height: 12px;
    background: #e9ecef;
    border-radius: 6px;
    overflow: hidden;
    margin: 10px 0;
}

.progresso-fill {
    height: 100%;
    background: linear-gradient(to right, #28a745, #17a2b8);
    transition: width 0.3s ease;
}

.estatisticas-leitura {
    background: #f8f9fa;
    padding: 20px;
    border-radius: 8px;
    margin: 20px 0;
}

.stats-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
    gap: 15px;
    margin-top: 15px;
}

.stat-item {
    display: flex;
    justify-content: space-between;
    padding: 10px;
    background: white;
    border-radius: 4px;
    border-left: 4px solid #007bff;
}

.stat-label {
    color: #6c757d;
}

.stat-value {
    font-weight: bold;
    color: #2c3e50;
}

.char-counter {
    text-align: right;
    font-size: 0.9em;
    color: #6c757d;
    margin-top: 5px;
}

.form-actions {
    display: flex;
    gap: 10px;
    justify-content: center;
    margin-top: 30px;
    padding-top: 20px;
    border-top: 1px solid #dee2e6;
}

.btn-primary, .btn-secondary, .btn-danger {
    padding: 10px 20px;
    border: none;
    border-radius: 5px;
    cursor: pointer;
    text-decoration: none;
    display: inline-block;
    transition: background 0.3s ease;
}

.btn-primary { background: #007bff; color: white; }
.btn-primary:hover { background: #0056b3; }

.btn-secondary { background: #6c757d; color: white; }
.btn-secondary:hover { background: #545b62; }

.btn-danger { background: #dc3545; color: white; }
.btn-danger:hover { background: #c82333; }
</style>

<script>
function atualizarDisplayProgresso(valor) {
    document.getElementById('valor-progresso').textContent = valor;
    document.getElementById('barra-fill').style.width = valor + '%';
    
    // Calcular páginas se disponível
    const totalPaginas = <?= $livro['numero_paginas'] ?? 0 ?>;
    if (totalPaginas > 0) {
        const paginasLidas = Math.round((valor / 100) * totalPaginas);
        document.getElementById('paginas-lidas').textContent = paginasLidas;
    }
    
    // Atualizar status automaticamente baseado no progresso
    if (valor == 0) {
        // Manter status atual se for "Para ler" ou "Não lido"
    } else if (valor > 0 && valor < 100) {
        document.querySelector('input[name="status"][value="Lendo"]').checked = true;
    } else if (valor == 100) {
        document.querySelector('input[name="status"][value="Lido"]').checked = true;
        document.getElementById('data_fim').disabled = false;
    }
    
    calcularRitmoMedio();
}

function atualizarFormularioPorStatus(status) {
    const progressoInput = document.getElementById('progresso');
    const dataFimInput = document.getElementById('data_fim');
    
    switch (status) {
        case 'Não lido':
        case 'Para ler':
            progressoInput.value = 0;
            atualizarDisplayProgresso(0);
            dataFimInput.disabled = true;
            dataFimInput.value = '';
            break;
        case 'Lendo':
            if (progressoInput.value == 0 || progressoInput.value == 100) {
                progressoInput.value = 50;
                atualizarDisplayProgresso(50);
            }
            dataFimInput.disabled = true;
            dataFimInput.value = '';
            break;
        case 'Lido':
            progressoInput.value = 100;
            atualizarDisplayProgresso(100);
            dataFimInput.disabled = false;
            if (!dataFimInput.value) {
                dataFimInput.value = new Date().toISOString().split('T')[0];
            }
            break;
        case 'Abandonado':
            dataFimInput.disabled = false;
            if (!dataFimInput.value) {
                dataFimInput.value = new Date().toISOString().split('T')[0];
            }
            break;
    }
}

function calcularRitmoMedio() {
    const dataInicio = document.getElementById('data_inicio').value;
    const progressoAtual = parseInt(document.getElementById('progresso').value);
    const totalPaginas = <?= $livro['numero_paginas'] ?? 0 ?>;
    
    if (dataInicio && progressoAtual > 0 && totalPaginas > 0) {
        const inicio = new Date(dataInicio);
        const hoje = new Date();
        const diasLendo = Math.max(1, Math.ceil((hoje - inicio) / (1000 * 60 * 60 * 24)));
        
        const paginasLidas = Math.round((progressoAtual / 100) * totalPaginas);
        const paginasPorDia = Math.round(paginasLidas / diasLendo);
        
        document.getElementById('ritmo-medio').textContent = paginasPorDia + ' páginas/dia';
    }
}

// Contador de caracteres para notas
document.getElementById('notas_pessoais').addEventListener('input', function() {
    const count = this.value.length;
    const counter = document.getElementById('char-count');
    counter.textContent = count;
    
    if (count > 1800) {
        counter.style.color = '#dc3545';
    } else if (count > 1500) {
        counter.style.color = '#ffc107';
    } else {
        counter.style.color = '#6c757d';
    }
});

// Calcular ritmo na inicialização
document.addEventListener('DOMContentLoaded', calcularRitmoMedio);
</script>
```

## 📚 5. Visualizar Lista de Leituras do Usuário

### Código PHP para Dashboard de Leituras
```php
<?php
function buscarLeiturasPorStatus($pdo, $usuario_id, $status = null) {
    $where_status = $status ? "AND l.status = ?" : "";
    
    $stmt = $pdo->prepare("
        SELECT 
            l.*,
            li.titulo,
            li.subtitulo,
            li.capa_url,
            li.numero_paginas,
            c.nome as categoria_nome,
            STRING_AGG(a.nome, ', ') as autores
        FROM leituras l
        INNER JOIN livros li ON l.livro_id = li.id AND li.ativo = true
        LEFT JOIN categorias c ON li.categoria_id = c.id
        LEFT JOIN livros_autores la ON li.id = la.livro_id
        LEFT JOIN autores a ON la.autor_id = a.id
        WHERE l.usuario_id = ? $where_status
        GROUP BY l.id, li.titulo, li.subtitulo, li.capa_url, li.numero_paginas, c.nome
        ORDER BY 
            CASE l.status
                WHEN 'Lendo' THEN 1
                WHEN 'Para ler' THEN 2
                WHEN 'Lido' THEN 3
                WHEN 'Abandonado' THEN 4
                ELSE 5
            END,
            l.updated_at DESC
    ");
    
    if ($status) {
        $stmt->execute([$usuario_id, $status]);
    } else {
        $stmt->execute([$usuario_id]);
    }
    
    return $stmt->fetchAll();
}

function calcularEstatisticasLeitura($pdo, $usuario_id, $periodo = null) {
    $where_periodo = "";
    $params = [$usuario_id];
    
    if ($periodo) {
        switch ($periodo) {
            case 'ano':
                $where_periodo = "AND EXTRACT(YEAR FROM l.data_fim) = EXTRACT(YEAR FROM CURRENT_DATE)";
                break;
            case 'mes':
                $where_periodo = "AND EXTRACT(YEAR FROM l.data_fim) = EXTRACT(YEAR FROM CURRENT_DATE) 
                                 AND EXTRACT(MONTH FROM l.data_fim) = EXTRACT(MONTH FROM CURRENT_DATE)";
                break;
            case '30dias':
                $where_periodo = "AND l.data_fim >= CURRENT_DATE - INTERVAL '30 days'";
                break;
        }
    }
    
    $stmt = $pdo->prepare("
        SELECT 
            COUNT(CASE WHEN l.status = 'Lendo' THEN 1 END) as lendo_atualmente,
            COUNT(CASE WHEN l.status = 'Para ler' THEN 1 END) as lista_para_ler,
            COUNT(CASE WHEN l.status = 'Lido' $where_periodo THEN 1 END) as livros_lidos,
            COUNT(CASE WHEN l.status = 'Abandonado' THEN 1 END) as livros_abandonados,
            COALESCE(SUM(CASE WHEN l.status = 'Lido' $where_periodo THEN li.numero_paginas END), 0) as total_paginas_lidas,
            ROUND(AVG(CASE 
                WHEN l.status = 'Lido' AND l.data_inicio IS NOT NULL AND l.data_fim IS NOT NULL $where_periodo
                THEN EXTRACT(EPOCH FROM (l.data_fim - l.data_inicio)) / 86400
            END), 1) as media_dias_leitura
        FROM leituras l
        INNER JOIN livros li ON l.livro_id = li.id
        WHERE l.usuario_id = ?
    ");
    
    $stmt->execute($params);
    return $stmt->fetch();
}
?>
```

## 📊 6. Relatórios de Progresso

### Consultas SQL para Estatísticas
```sql
-- Livros mais lidos no mês
SELECT 
    l.titulo,
    COUNT(le.id) as leitores_mes,
    ROUND(AVG(le.progresso), 1) as progresso_medio
FROM livros l
INNER JOIN leituras le ON l.id = le.livro_id
WHERE le.updated_at >= DATE_TRUNC('month', CURRENT_DATE)
  AND le.status IN ('Lendo', 'Lido')
GROUP BY l.id, l.titulo
ORDER BY leitores_mes DESC
LIMIT 10;

-- Usuários mais ativos em leitura
SELECT 
    u.nome,
    COUNT(CASE WHEN l.status = 'Lido' THEN 1 END) as livros_lidos,
    COUNT(CASE WHEN l.status = 'Lendo' THEN 1 END) as lendo_atualmente,
    COALESCE(SUM(CASE WHEN l.status = 'Lido' THEN li.numero_paginas END), 0) as total_paginas
FROM usuarios u
LEFT JOIN leituras l ON u.id = l.usuario_id
LEFT JOIN livros li ON l.livro_id = li.id
WHERE u.ativo = true
GROUP BY u.id, u.nome
ORDER BY livros_lidos DESC, total_paginas DESC
LIMIT 20;

-- Metas de leitura mensal
WITH leituras_mes AS (
    SELECT 
        usuario_id,
        COUNT(*) as livros_lidos_mes,
        SUM(li.numero_paginas) as paginas_lidas_mes
    FROM leituras l
    INNER JOIN livros li ON l.livro_id = li.id
    WHERE l.status = 'Lido'
      AND EXTRACT(YEAR FROM l.data_fim) = EXTRACT(YEAR FROM CURRENT_DATE)
      AND EXTRACT(MONTH FROM l.data_fim) = EXTRACT(MONTH FROM CURRENT_DATE)
    GROUP BY usuario_id
)
SELECT 
    u.nome,
    COALESCE(lm.livros_lidos_mes, 0) as livros_mes,
    COALESCE(lm.paginas_lidas_mes, 0) as paginas_mes,
    CASE 
        WHEN lm.livros_lidos_mes >= 2 THEN 'Meta alcançada! 🎉'
        WHEN lm.livros_lidos_mes >= 1 THEN 'Quase lá! 📚'
        ELSE 'Vamos começar! 💪'
    END as status_meta
FROM usuarios u
LEFT JOIN leituras_mes lm ON u.id = lm.usuario_id
WHERE u.ativo = true
ORDER BY lm.livros_lidos_mes DESC NULLS LAST;
```

## 🎯 7. Metas de Leitura

### Sistema de Metas Personalizadas
```php
<?php
function definirMetaLeitura($pdo, $usuario_id, $ano, $meta_livros, $meta_paginas = null) {
    try {
        $stmt = $pdo->prepare("
            INSERT INTO metas_leitura (usuario_id, ano, meta_livros, meta_paginas)
            VALUES (?, ?, ?, ?)
            ON CONFLICT (usuario_id, ano) 
            DO UPDATE SET 
                meta_livros = EXCLUDED.meta_livros,
                meta_paginas = EXCLUDED.meta_paginas,
                updated_at = CURRENT_TIMESTAMP
            RETURNING id
        ");
        
        $stmt->execute([$usuario_id, $ano, $meta_livros, $meta_paginas]);
        
        return [
            'sucesso' => true,
            'mensagem' => "Meta definida: $meta_livros livros para $ano"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro ao definir meta: ' . $e->getMessage()];
    }
}

function verificarProgressoMeta($pdo, $usuario_id, $ano) {
    $stmt = $pdo->prepare("
        SELECT 
            m.meta_livros,
            m.meta_paginas,
            COUNT(CASE WHEN l.status = 'Lido' 
                       AND EXTRACT(YEAR FROM l.data_fim) = ? THEN 1 END) as livros_lidos,
            COALESCE(SUM(CASE WHEN l.status = 'Lido' 
                              AND EXTRACT(YEAR FROM l.data_fim) = ? 
                              THEN li.numero_paginas END), 0) as paginas_lidas
        FROM metas_leitura m
        LEFT JOIN leituras l ON m.usuario_id = l.usuario_id
        LEFT JOIN livros li ON l.livro_id = li.id
        WHERE m.usuario_id = ? AND m.ano = ?
        GROUP BY m.meta_livros, m.meta_paginas
    ");
    
    $stmt->execute([$ano, $ano, $usuario_id, $ano]);
    $resultado = $stmt->fetch();
    
    if ($resultado) {
        $progresso_livros = $resultado['meta_livros'] > 0 
            ? round(($resultado['livros_lidos'] / $resultado['meta_livros']) * 100, 1) 
            : 0;
            
        $progresso_paginas = $resultado['meta_paginas'] > 0 
            ? round(($resultado['paginas_lidas'] / $resultado['meta_paginas']) * 100, 1) 
            : 0;
        
        $resultado['progresso_livros'] = $progresso_livros;
        $resultado['progresso_paginas'] = $progresso_paginas;
    }
    
    return $resultado;
}
?>
```

## 🚀 Próximos Passos

Após implementar o controle de leituras:
1. Configure o [Tutorial 8: Sistema de Favoritos](08-sistema-favoritos.md)
2. Desenvolva o [Tutorial 11: Dashboard de Estatísticas](11-dashboard-estatisticas.md)
3. Implemente notificações de progresso e lembretes

---

💡 **Dica**: Use as estatísticas de leitura para motivar os usuários com badges e conquistas baseadas em suas metas.