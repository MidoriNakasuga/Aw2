# 👨‍💼 Tutorial 4: Gerenciamento de Autores

Este tutorial explica como implementar o sistema completo de cadastro e gerenciamento de autores, incluindo biografias, relacionamentos com livros e funcionalidades avançadas de descoberta.

## 🎯 O que você vai aprender

- Cadastrar autores com informações completas
- Gerenciar biografias e dados pessoais
- Relacionar autores com livros (muitos para muitos)
- Sistema de tipos de participação (autor, co-autor, tradutor, etc.)
- Buscar e filtrar autores
- Página de perfil completa do autor
- Estatísticas e rankings de autores

## 📋 Pré-requisitos

- Sistema de usuários funcionando
- Tabelas `autores` e `livros_autores` criadas
- Sistema de livros implementado
- Permissões de administrador configuradas

## 🗂️ 1. Estrutura da Tabela `autores`

### Schema da Tabela
```sql
CREATE TABLE autores (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(200) NOT NULL,
    nome_completo VARCHAR(300),
    pseudonimo VARCHAR(200),
    biografia TEXT,
    data_nascimento DATE,
    data_falecimento DATE,
    nacionalidade VARCHAR(100),
    foto_url VARCHAR(500),
    website_url VARCHAR(300),
    twitter_url VARCHAR(300),
    instagram_url VARCHAR(300),
    wikipedia_url VARCHAR(300),
    usuario_cadastro_id UUID REFERENCES usuarios(id),
    ativo BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(nome, data_nascimento)  -- Evitar duplicatas
);

-- Índices para busca e performance
CREATE INDEX idx_autores_nome ON autores USING gin(to_tsvector('portuguese', nome));
CREATE INDEX idx_autores_nacionalidade ON autores(nacionalidade);
CREATE INDEX idx_autores_ativo ON autores(ativo);
```

## ➕ 2. Cadastrar Novo Autor

### Função PHP para Cadastro Completo
```php
<?php
function cadastrarAutor($pdo, $dados_autor, $usuario_id) {
    try {
        // Validar dados obrigatórios
        $validacao = validarDadosAutor($dados_autor);
        if (!$validacao['valido']) {
            return ['sucesso' => false, 'erro' => $validacao['erro']];
        }
        
        // Verificar duplicatas
        $duplicata = verificarAutorDuplicado($pdo, $dados_autor['nome'], $dados_autor['data_nascimento'] ?? null);
        if ($duplicata['tem_duplicata']) {
            return [
                'sucesso' => false, 
                'erro' => 'Autor similar já cadastrado: ' . $duplicata['autor_similar']['nome'],
                'sugestao_merge' => $duplicata['autor_similar']
            ];
        }
        
        // Inserir novo autor
        $stmt = $pdo->prepare("
            INSERT INTO autores (
                nome, nome_completo, pseudonimo, biografia, 
                data_nascimento, data_falecimento, nacionalidade,
                foto_url, website_url, twitter_url, instagram_url, wikipedia_url,
                usuario_cadastro_id
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            RETURNING id, nome, created_at
        ");
        
        $stmt->execute([
            $dados_autor['nome'],
            $dados_autor['nome_completo'] ?? null,
            $dados_autor['pseudonimo'] ?? null,
            $dados_autor['biografia'] ?? null,
            $dados_autor['data_nascimento'] ?? null,
            $dados_autor['data_falecimento'] ?? null,
            $dados_autor['nacionalidade'] ?? null,
            $dados_autor['foto_url'] ?? null,
            $dados_autor['website_url'] ?? null,
            $dados_autor['twitter_url'] ?? null,
            $dados_autor['instagram_url'] ?? null,
            $dados_autor['wikipedia_url'] ?? null,
            $usuario_id
        ]);
        
        $autor = $stmt->fetch();
        
        return [
            'sucesso' => true,
            'autor' => $autor,
            'mensagem' => "Autor '{$autor['nome']}' cadastrado com sucesso!"
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro no cadastro: ' . $e->getMessage()];
    }
}

function validarDadosAutor($dados) {
    $erros = [];
    
    // Nome obrigatório
    if (empty(trim($dados['nome']))) {
        $erros[] = 'Nome do autor é obrigatório';
    } elseif (strlen($dados['nome']) > 200) {
        $erros[] = 'Nome muito longo (máximo 200 caracteres)';
    }
    
    // Validar datas se fornecidas
    if (!empty($dados['data_nascimento'])) {
        $nascimento = DateTime::createFromFormat('Y-m-d', $dados['data_nascimento']);
        if (!$nascimento || $nascimento->format('Y-m-d') !== $dados['data_nascimento']) {
            $erros[] = 'Data de nascimento inválida';
        } elseif ($nascimento > new DateTime()) {
            $erros[] = 'Data de nascimento não pode ser futura';
        }
    }
    
    if (!empty($dados['data_falecimento'])) {
        $falecimento = DateTime::createFromFormat('Y-m-d', $dados['data_falecimento']);
        if (!$falecimento || $falecimento->format('Y-m-d') !== $dados['data_falecimento']) {
            $erros[] = 'Data de falecimento inválida';
        }
        
        // Validar ordem das datas
        if (!empty($dados['data_nascimento'])) {
            $nascimento = new DateTime($dados['data_nascimento']);
            if ($falecimento <= $nascimento) {
                $erros[] = 'Data de falecimento deve ser posterior ao nascimento';
            }
        }
    }
    
    // Validar URLs se fornecidas
    $urls = ['foto_url', 'website_url', 'twitter_url', 'instagram_url', 'wikipedia_url'];
    foreach ($urls as $campo) {
        if (!empty($dados[$campo]) && !filter_var($dados[$campo], FILTER_VALIDATE_URL)) {
            $erros[] = "URL inválida para $campo";
        }
    }
    
    // Validar biografia
    if (!empty($dados['biografia']) && strlen($dados['biografia']) > 5000) {
        $erros[] = 'Biografia muito longa (máximo 5000 caracteres)';
    }
    
    return [
        'valido' => empty($erros),
        'erro' => implode('; ', $erros)
    ];
}

function verificarAutorDuplicado($pdo, $nome, $data_nascimento = null) {
    // Buscar autores com nomes similares
    $stmt = $pdo->prepare("
        SELECT id, nome, data_nascimento, nacionalidade,
               similarity(nome, ?) as similaridade
        FROM autores
        WHERE ativo = true 
          AND (similarity(nome, ?) > 0.7 OR nome ILIKE ?)
        ORDER BY similaridade DESC
        LIMIT 5
    ");
    
    $nome_like = "%$nome%";
    $stmt->execute([$nome, $nome, $nome_like]);
    $similares = $stmt->fetchAll();
    
    foreach ($similares as $similar) {
        // Se tem data de nascimento, usar para validação mais precisa
        if ($data_nascimento && $similar['data_nascimento']) {
            if ($similar['data_nascimento'] === $data_nascimento) {
                return [
                    'tem_duplicata' => true,
                    'autor_similar' => $similar
                ];
            }
        } elseif ($similar['similaridade'] > 0.8) {
            // Alta similaridade sem confirmação de data
            return [
                'tem_duplicata' => true,
                'autor_similar' => $similar
            ];
        }
    }
    
    return ['tem_duplicata' => false];
}
?>
```

## 📝 3. Formulário de Cadastro de Autores

### HTML Completo para Cadastro
```html
<!-- cadastro_autor.php -->
<div class="cadastro-autor-container">
    <h2>➕ Cadastrar Novo Autor</h2>
    
    <form method="POST" action="processar_autor.php" enctype="multipart/form-data" id="form-autor">
        <div class="form-sections">
            <!-- Informações Básicas -->
            <fieldset class="form-section">
                <legend>📋 Informações Básicas</legend>
                
                <div class="form-row">
                    <div class="form-group">
                        <label for="nome">Nome Principal*:</label>
                        <input type="text" 
                               id="nome" 
                               name="nome" 
                               required 
                               maxlength="200"
                               placeholder="Como o autor é mais conhecido">
                        <small>Nome pelo qual o autor é popularmente conhecido</small>
                    </div>
                    
                    <div class="form-group">
                        <label for="nome_completo">Nome Completo:</label>
                        <input type="text" 
                               id="nome_completo" 
                               name="nome_completo" 
                               maxlength="300"
                               placeholder="Nome completo do autor">
                    </div>
                </div>
                
                <div class="form-group">
                    <label for="pseudonimo">Pseudônimos:</label>
                    <input type="text" 
                           id="pseudonimo" 
                           name="pseudonimo" 
                           maxlength="200"
                           placeholder="Outros nomes usados pelo autor (separados por vírgula)">
                    <small>Ex: Mark Twain, George Orwell</small>
                </div>
                
                <div class="form-group">
                    <label for="biografia">Biografia:</label>
                    <textarea id="biografia" 
                              name="biografia" 
                              rows="6" 
                              maxlength="5000"
                              placeholder="Conte sobre a vida e obra do autor..."></textarea>
                    <div class="char-counter">
                        <span id="biografia-count">0</span>/5000 caracteres
                    </div>
                </div>
            </fieldset>

            <!-- Dados Pessoais -->
            <fieldset class="form-section">
                <legend>👤 Dados Pessoais</legend>
                
                <div class="form-row">
                    <div class="form-group">
                        <label for="data_nascimento">Data de Nascimento:</label>
                        <input type="date" 
                               id="data_nascimento" 
                               name="data_nascimento"
                               max="<?= date('Y-m-d') ?>">
                    </div>
                    
                    <div class="form-group">
                        <label for="data_falecimento">Data de Falecimento:</label>
                        <input type="date" 
                               id="data_falecimento" 
                               name="data_falecimento"
                               max="<?= date('Y-m-d') ?>"
                               disabled>
                        <small>Será habilitado se necessário</small>
                    </div>
                </div>
                
                <div class="form-group">
                    <label for="nacionalidade">Nacionalidade:</label>
                    <select id="nacionalidade" name="nacionalidade">
                        <option value="">Selecione uma nacionalidade</option>
                        <?php
                        $nacionalidades = [
                            'Brasileira', 'Americana', 'Inglesa', 'Francesa', 'Alemã', 
                            'Espanhola', 'Italiana', 'Portuguesa', 'Russa', 'Japonesa',
                            'Chinesa', 'Indiana', 'Mexicana', 'Argentina', 'Chilena',
                            'Colombiana', 'Peruana', 'Venezuelana', 'Uruguaia', 'Paraguaia'
                        ];
                        foreach ($nacionalidades as $nacionalidade) {
                            echo "<option value='$nacionalidade'>$nacionalidade</option>";
                        }
                        ?>
                        <option value="Outra">Outra</option>
                    </select>
                </div>
                
                <div class="form-group" id="nacionalidade-outro" style="display: none;">
                    <label for="nacionalidade_outro">Especificar Nacionalidade:</label>
                    <input type="text" id="nacionalidade_outro" name="nacionalidade_outro" maxlength="100">
                </div>
            </fieldset>

            <!-- Foto e Mídias -->
            <fieldset class="form-section">
                <legend>🖼️ Foto e Mídias</legend>
                
                <div class="foto-section">
                    <div class="foto-upload">
                        <label for="foto">Upload da Foto:</label>
                        <input type="file" 
                               id="foto" 
                               name="foto" 
                               accept="image/jpeg,image/png,image/webp">
                        <small>Formatos: JPG, PNG, WebP. Máximo: 2MB</small>
                        
                        <div id="preview-foto" class="foto-preview"></div>
                    </div>
                    
                    <div class="form-group">
                        <label for="foto_url">Ou URL da Foto:</label>
                        <input type="url" 
                               id="foto_url" 
                               name="foto_url" 
                               placeholder="https://exemplo.com/foto.jpg">
                    </div>
                </div>
            </fieldset>

            <!-- Links e Redes Sociais -->
            <fieldset class="form-section">
                <legend>🌐 Links e Redes Sociais</legend>
                
                <div class="form-row">
                    <div class="form-group">
                        <label for="website_url">Website/Blog Oficial:</label>
                        <input type="url" 
                               id="website_url" 
                               name="website_url" 
                               placeholder="https://autorexemplo.com">
                    </div>
                    
                    <div class="form-group">
                        <label for="wikipedia_url">Página da Wikipedia:</label>
                        <input type="url" 
                               id="wikipedia_url" 
                               name="wikipedia_url" 
                               placeholder="https://pt.wikipedia.org/wiki/Autor">
                    </div>
                </div>
                
                <div class="form-row">
                    <div class="form-group">
                        <label for="twitter_url">Twitter/X:</label>
                        <div class="input-with-prefix">
                            <span class="prefix">@</span>
                            <input type="text" 
                                   id="twitter_handle" 
                                   name="twitter_handle" 
                                   placeholder="autorexemplo">
                        </div>
                        <input type="hidden" id="twitter_url" name="twitter_url">
                    </div>
                    
                    <div class="form-group">
                        <label for="instagram_url">Instagram:</label>
                        <div class="input-with-prefix">
                            <span class="prefix">@</span>
                            <input type="text" 
                                   id="instagram_handle" 
                                   name="instagram_handle" 
                                   placeholder="autorexemplo">
                        </div>
                        <input type="hidden" id="instagram_url" name="instagram_url">
                    </div>
                </div>
            </fieldset>
        </div>
        
        <!-- Ações do Formulário -->
        <div class="form-actions">
            <button type="submit" name="action" value="cadastrar" class="btn-primary">
                💾 Cadastrar Autor
            </button>
            <button type="submit" name="action" value="cadastrar_continuar" class="btn-secondary">
                ➕ Cadastrar e Continuar
            </button>
            <button type="reset" class="btn-reset">🔄 Limpar Formulário</button>
            <a href="listar_autores.php" class="btn-cancel">❌ Cancelar</a>
        </div>
    </form>
</div>

<style>
.cadastro-autor-container {
    max-width: 900px;
    margin: 0 auto;
    padding: 20px;
    background: white;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
}

.form-sections {
    display: flex;
    flex-direction: column;
    gap: 30px;
}

.form-section {
    border: 1px solid #e1e5e9;
    border-radius: 8px;
    padding: 25px;
    background: #f8f9fa;
}

.form-section legend {
    background: white;
    padding: 10px 20px;
    border: 1px solid #e1e5e9;
    border-radius: 5px;
    font-weight: 600;
    color: #495057;
}

.form-row {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 20px;
}

.form-group {
    display: flex;
    flex-direction: column;
    gap: 8px;
}

.form-group label {
    font-weight: 500;
    color: #495057;
}

.form-group input,
.form-group textarea,
.form-group select {
    padding: 12px;
    border: 2px solid #dee2e6;
    border-radius: 6px;
    font-size: 1em;
    transition: border-color 0.3s, box-shadow 0.3s;
}

.form-group input:focus,
.form-group textarea:focus,
.form-group select:focus {
    outline: none;
    border-color: #80bdff;
    box-shadow: 0 0 0 0.2rem rgba(0,123,255,0.25);
}

.form-group small {
    color: #6c757d;
    font-size: 0.9em;
}

.char-counter {
    text-align: right;
    font-size: 0.9em;
    color: #6c757d;
}

.input-with-prefix {
    position: relative;
    display: flex;
    align-items: center;
}

.input-with-prefix .prefix {
    position: absolute;
    left: 12px;
    color: #6c757d;
    font-weight: 500;
    z-index: 1;
}

.input-with-prefix input {
    padding-left: 35px;
}

.foto-section {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 20px;
    align-items: start;
}

.foto-upload {
    display: flex;
    flex-direction: column;
    gap: 10px;
}

.foto-preview {
    width: 150px;
    height: 150px;
    border: 2px dashed #dee2e6;
    border-radius: 8px;
    display: flex;
    align-items: center;
    justify-content: center;
    color: #6c757d;
    background: #f8f9fa;
    overflow: hidden;
    margin-top: 10px;
}

.foto-preview img {
    width: 100%;
    height: 100%;
    object-fit: cover;
    border-radius: 6px;
}

.foto-preview.empty::before {
    content: '📸 Preview da foto';
    text-align: center;
}

.form-actions {
    display: flex;
    gap: 15px;
    justify-content: center;
    padding: 30px 0;
    border-top: 1px solid #dee2e6;
    margin-top: 30px;
}

.form-actions button,
.form-actions a {
    padding: 12px 24px;
    border: none;
    border-radius: 6px;
    font-size: 1em;
    text-decoration: none;
    cursor: pointer;
    transition: all 0.3s ease;
    display: inline-flex;
    align-items: center;
    gap: 8px;
}

.btn-primary {
    background: #007bff;
    color: white;
}

.btn-primary:hover {
    background: #0056b3;
    transform: translateY(-1px);
}

.btn-secondary {
    background: #28a745;
    color: white;
}

.btn-secondary:hover {
    background: #1e7e34;
    transform: translateY(-1px);
}

.btn-reset {
    background: #ffc107;
    color: #212529;
}

.btn-reset:hover {
    background: #e0a800;
}

.btn-cancel {
    background: #6c757d;
    color: white;
}

.btn-cancel:hover {
    background: #545b62;
}

@media (max-width: 768px) {
    .form-row {
        grid-template-columns: 1fr;
    }
    
    .foto-section {
        grid-template-columns: 1fr;
    }
    
    .form-actions {
        flex-direction: column;
        align-items: center;
    }
    
    .form-actions button,
    .form-actions a {
        width: 100%;
        max-width: 300px;
        justify-content: center;
    }
}
</style>

<script>
// Contador de caracteres para biografia
document.getElementById('biografia').addEventListener('input', function() {
    const count = this.value.length;
    const counter = document.getElementById('biografia-count');
    counter.textContent = count;
    
    if (count > 4500) {
        counter.style.color = '#dc3545';
    } else if (count > 4000) {
        counter.style.color = '#ffc107';
    } else {
        counter.style.color = '#6c757d';
    }
});

// Gerenciar nacionalidade "Outra"
document.getElementById('nacionalidade').addEventListener('change', function() {
    const outroDiv = document.getElementById('nacionalidade-outro');
    if (this.value === 'Outra') {
        outroDiv.style.display = 'block';
        document.getElementById('nacionalidade_outro').required = true;
    } else {
        outroDiv.style.display = 'none';
        document.getElementById('nacionalidade_outro').required = false;
    }
});

// Habilitar data de falecimento
document.getElementById('data_nascimento').addEventListener('change', function() {
    const falecimento = document.getElementById('data_falecimento');
    if (this.value) {
        falecimento.disabled = false;
        falecimento.min = this.value;
    } else {
        falecimento.disabled = true;
        falecimento.value = '';
    }
});

// Gerar URLs das redes sociais
document.getElementById('twitter_handle').addEventListener('input', function() {
    const url = this.value ? `https://twitter.com/${this.value}` : '';
    document.getElementById('twitter_url').value = url;
});

document.getElementById('instagram_handle').addEventListener('input', function() {
    const url = this.value ? `https://instagram.com/${this.value}` : '';
    document.getElementById('instagram_url').value = url;
});

// Preview da foto
document.getElementById('foto').addEventListener('change', function() {
    const file = this.files[0];
    const preview = document.getElementById('preview-foto');
    
    if (file) {
        if (file.type.match('image.*')) {
            const reader = new FileReader();
            reader.onload = function(e) {
                preview.innerHTML = `<img src="${e.target.result}" alt="Preview">`;
                preview.classList.remove('empty');
            };
            reader.readAsDataURL(file);
        } else {
            alert('Por favor, selecione uma imagem válida.');
            this.value = '';
        }
    } else {
        preview.innerHTML = '';
        preview.classList.add('empty');
    }
});

document.getElementById('foto_url').addEventListener('change', function() {
    const url = this.value;
    const preview = document.getElementById('preview-foto');
    
    if (url && this.validity.valid) {
        preview.innerHTML = `<img src="${url}" alt="Preview" onerror="this.parentNode.innerHTML='❌ Erro ao carregar imagem'">`;
        preview.classList.remove('empty');
        
        // Limpar upload de arquivo se URL foi fornecida
        document.getElementById('foto').value = '';
    }
});

// Validação final do formulário
document.getElementById('form-autor').addEventListener('submit', function(e) {
    const nome = document.getElementById('nome').value.trim();
    if (!nome) {
        e.preventDefault();
        alert('Nome do autor é obrigatório.');
        return;
    }
    
    // Validar datas
    const nascimento = document.getElementById('data_nascimento').value;
    const falecimento = document.getElementById('data_falecimento').value;
    
    if (nascimento && falecimento) {
        if (new Date(falecimento) <= new Date(nascimento)) {
            e.preventDefault();
            alert('Data de falecimento deve ser posterior ao nascimento.');
            return;
        }
    }
    
    // Processar nacionalidade personalizada
    const nacionalidade = document.getElementById('nacionalidade').value;
    if (nacionalidade === 'Outra') {
        const outro = document.getElementById('nacionalidade_outro').value.trim();
        if (!outro) {
            e.preventDefault();
            alert('Por favor, especifique a nacionalidade.');
            return;
        }
        // Substituir o valor
        document.getElementById('nacionalidade').value = outro;
    }
});
</script>
```

## 👥 4. Listar e Buscar Autores

### Função PHP para Listagem
```php
<?php
function buscarAutores($pdo, $filtros = []) {
    // Filtros padrão
    $params = array_merge([
        'termo' => '',
        'nacionalidade' => '',
        'ordem' => 'nome',
        'direcao' => 'asc',
        'limit' => 20,
        'offset' => 0
    ], $filtros);
    
    // Construir query base
    $where_conditions = ['a.ativo = true'];
    $query_params = [];
    
    // Filtro por termo de busca
    if (!empty($params['termo'])) {
        $where_conditions[] = "(
            a.nome ILIKE ? OR 
            a.nome_completo ILIKE ? OR 
            a.pseudonimo ILIKE ? OR
            similarity(a.nome, ?) > 0.3
        )";
        $termo_like = "%{$params['termo']}%";
        $query_params = array_merge($query_params, [$termo_like, $termo_like, $termo_like, $params['termo']]);
    }
    
    // Filtro por nacionalidade
    if (!empty($params['nacionalidade'])) {
        $where_conditions[] = "a.nacionalidade = ?";
        $query_params[] = $params['nacionalidade'];
    }
    
    // Construir ORDER BY
    $ordem_validas = ['nome', 'data_nascimento', 'nacionalidade', 'total_livros', 'created_at'];
    $ordem = in_array($params['ordem'], $ordem_validas) ? $params['ordem'] : 'nome';
    $direcao = strtolower($params['direcao']) === 'desc' ? 'DESC' : 'ASC';
    
    $order_by = "ORDER BY ";
    switch ($ordem) {
        case 'total_livros':
            $order_by .= "COUNT(la.livro_id) $direcao, a.nome ASC";
            break;
        case 'data_nascimento':
            $order_by .= "a.data_nascimento $direcao NULLS LAST, a.nome ASC";
            break;
        default:
            $order_by .= "a.$ordem $direcao";
    }
    
    // Query principal
    $where_clause = implode(' AND ', $where_conditions);
    $query = "
        SELECT 
            a.id,
            a.nome,
            a.nome_completo,
            a.pseudonimo,
            a.data_nascimento,
            a.data_falecimento,
            a.nacionalidade,
            a.foto_url,
            a.biografia,
            COUNT(DISTINCT la.livro_id) as total_livros,
            COUNT(DISTINCT CASE WHEN l.ativo = true THEN la.livro_id END) as livros_ativos,
            STRING_AGG(DISTINCT l.titulo, ', ' ORDER BY l.titulo LIMIT 3) as primeiros_livros
        FROM autores a
        LEFT JOIN livros_autores la ON a.id = la.autor_id
        LEFT JOIN livros l ON la.livro_id = l.id
        WHERE $where_clause
        GROUP BY a.id, a.nome, a.nome_completo, a.pseudonimo, a.data_nascimento, 
                 a.data_falecimento, a.nacionalidade, a.foto_url, a.biografia
        $order_by
        LIMIT ? OFFSET ?
    ";
    
    $query_params[] = $params['limit'];
    $query_params[] = $params['offset'];
    
    $stmt = $pdo->prepare($query);
    $stmt->execute($query_params);
    $autores = $stmt->fetchAll();
    
    // Contar total
    $count_query = "
        SELECT COUNT(DISTINCT a.id)
        FROM autores a
        LEFT JOIN livros_autores la ON a.id = la.autor_id
        LEFT JOIN livros l ON la.livro_id = l.id
        WHERE $where_clause
    ";
    
    $count_params = array_slice($query_params, 0, -2); // Remove limit e offset
    $stmt_count = $pdo->prepare($count_query);
    $stmt_count->execute($count_params);
    $total = $stmt_count->fetchColumn();
    
    return [
        'autores' => $autores,
        'total' => $total,
        'pagina_atual' => floor($params['offset'] / $params['limit']) + 1,
        'total_paginas' => ceil($total / $params['limit'])
    ];
}

function buscarAutorCompleto($pdo, $autor_id) {
    $stmt = $pdo->prepare("
        SELECT 
            a.*,
            COUNT(DISTINCT la.livro_id) as total_livros,
            COUNT(DISTINCT CASE WHEN l.ativo = true THEN la.livro_id END) as livros_ativos,
            ROUND(AVG(av.nota), 2) as media_avaliacoes,
            COUNT(av.id) as total_avaliacoes
        FROM autores a
        LEFT JOIN livros_autores la ON a.id = la.autor_id
        LEFT JOIN livros l ON la.livro_id = l.id
        LEFT JOIN avaliacoes av ON l.id = av.livro_id
        WHERE a.id = ? AND a.ativo = true
        GROUP BY a.id
    ");
    
    $stmt->execute([$autor_id]);
    $autor = $stmt->fetch();
    
    if (!$autor) {
        return null;
    }
    
    // Buscar livros do autor
    $stmt = $pdo->prepare("
        SELECT 
            l.id,
            l.titulo,
            l.capa_url,
            l.data_publicacao,
            la.tipo_participacao,
            c.nome as categoria_nome,
            e.nome as editora_nome,
            ROUND(AVG(av.nota), 2) as media_avaliacoes,
            COUNT(av.id) as total_avaliacoes
        FROM livros l
        INNER JOIN livros_autores la ON l.id = la.livro_id
        LEFT JOIN categorias c ON l.categoria_id = c.id
        LEFT JOIN editoras e ON l.editora_id = e.id
        LEFT JOIN avaliacoes av ON l.id = av.livro_id
        WHERE la.autor_id = ? AND l.ativo = true
        GROUP BY l.id, l.titulo, l.capa_url, l.data_publicacao, la.tipo_participacao, c.nome, e.nome
        ORDER BY l.data_publicacao DESC NULLS LAST, l.titulo
    ");
    
    $stmt->execute([$autor_id]);
    $autor['livros'] = $stmt->fetchAll();
    
    return $autor;
}
?>
```

## 🚀 Próximos Passos

Após implementar o gerenciamento de autores:
1. Configure o [Tutorial 5: Gerenciamento de Categorias](05-gerenciamento-categorias.md)
2. Implemente páginas de perfil detalhadas para cada autor
3. Desenvolva sistema de notificações para novos lançamentos

---

💡 **Dica**: Mantenha as informações dos autores sempre atualizadas e incentive os usuários a contribuir com correções e adições às biografias.