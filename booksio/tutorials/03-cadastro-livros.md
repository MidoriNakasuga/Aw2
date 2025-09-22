# 📚 Tutorial 3: Cadastro de Livros

Este tutorial explica como implementar o sistema completo de cadastro e gerenciamento de livros, incluindo relacionamentos com autores, editoras e categorias.

## 🎯 O que você vai aprender

- Como cadastrar livros com todas as informações
- Relacionar livros com autores (muitos para muitos)
- Associar editoras e categorias
- Validar dados como ISBN
- Gerenciar capas de livros
- Sistema de tags personalizáveis

## 📋 Pré-requisitos

- Sistema de usuários configurado
- Tabelas `livros`, `autores`, `editoras`, `categorias` criadas
- Usuário autenticado para cadastrar livros

## 🗂️ 1. Estrutura das Tabelas Principais

### Tabela `livros`
```sql
CREATE TABLE livros (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    titulo VARCHAR(300) NOT NULL,
    subtitulo VARCHAR(300),
    descricao TEXT,
    isbn_10 VARCHAR(10),
    isbn_13 VARCHAR(13),
    data_publicacao DATE,
    numero_paginas INTEGER,
    idioma VARCHAR(50) DEFAULT 'Português',
    capa_url VARCHAR(500),
    preco DECIMAL(10,2),
    categoria_id UUID REFERENCES categorias(id),
    editora_id UUID REFERENCES editoras(id),
    usuario_cadastro_id UUID REFERENCES usuarios(id),
    ativo BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### Tabela de Relacionamento `livros_autores`
```sql
CREATE TABLE livros_autores (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    autor_id UUID REFERENCES autores(id) ON DELETE CASCADE,
    tipo_participacao VARCHAR(50) DEFAULT 'Autor',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(livro_id, autor_id, tipo_participacao)
);
```

## ➕ 2. Cadastrar Novo Livro

### Função PHP para Cadastro Completo
```php
<?php
function cadastrarLivro($pdo, $dados_livro, $usuario_id) {
    try {
        $pdo->beginTransaction();
        
        // Validar dados obrigatórios
        $validacao = validarDadosLivro($dados_livro);
        if (!$validacao['valido']) {
            throw new Exception($validacao['erro']);
        }
        
        // Verificar duplicatas por título e ISBN
        $duplicata = verificarLivroDuplicado($pdo, $dados_livro['titulo'], $dados_livro['isbn_13'] ?? null);
        if ($duplicata['tem_duplicata']) {
            throw new Exception("Livro similar já cadastrado: " . $duplicata['livro_similar']['titulo']);
        }
        
        // Inserir livro principal
        $stmt = $pdo->prepare("
            INSERT INTO livros (
                titulo, subtitulo, descricao, isbn_10, isbn_13, 
                data_publicacao, numero_paginas, idioma, capa_url, preco,
                categoria_id, editora_id, usuario_cadastro_id
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            RETURNING id, titulo, created_at
        ");
        
        $stmt->execute([
            $dados_livro['titulo'],
            $dados_livro['subtitulo'] ?? null,
            $dados_livro['descricao'] ?? null,
            $dados_livro['isbn_10'] ?? null,
            $dados_livro['isbn_13'] ?? null,
            $dados_livro['data_publicacao'] ?? null,
            $dados_livro['numero_paginas'] ?? null,
            $dados_livro['idioma'] ?? 'Português',
            $dados_livro['capa_url'] ?? null,
            $dados_livro['preco'] ?? null,
            $dados_livro['categoria_id'] ?? null,
            $dados_livro['editora_id'] ?? null,
            $usuario_id
        ]);
        
        $livro = $stmt->fetch();
        $livro_id = $livro['id'];
        
        // Associar autores se fornecidos
        if (!empty($dados_livro['autores'])) {
            associarAutoresLivro($pdo, $livro_id, $dados_livro['autores']);
        }
        
        // Associar tags se fornecidas
        if (!empty($dados_livro['tags'])) {
            associarTagsLivro($pdo, $livro_id, $dados_livro['tags']);
        }
        
        $pdo->commit();
        
        // Buscar dados completos do livro cadastrado
        $livro_completo = buscarLivroCompleto($pdo, $livro_id);
        
        return [
            'sucesso' => true,
            'livro' => $livro_completo,
            'mensagem' => 'Livro cadastrado com sucesso!'
        ];
        
    } catch (Exception $e) {
        $pdo->rollBack();
        return ['sucesso' => false, 'erro' => $e->getMessage()];
    }
}

function validarDadosLivro($dados) {
    $erros = [];
    
    // Título obrigatório
    if (empty($dados['titulo'])) {
        $erros[] = 'Título é obrigatório';
    } elseif (strlen($dados['titulo']) > 300) {
        $erros[] = 'Título muito longo (máximo 300 caracteres)';
    }
    
    // Validar ISBN se fornecido
    if (!empty($dados['isbn_13'])) {
        if (!validarISBN13($dados['isbn_13'])) {
            $erros[] = 'ISBN-13 inválido';
        }
    }
    
    if (!empty($dados['isbn_10'])) {
        if (!validarISBN10($dados['isbn_10'])) {
            $erros[] = 'ISBN-10 inválido';
        }
    }
    
    // Validar número de páginas
    if (!empty($dados['numero_paginas'])) {
        if (!is_numeric($dados['numero_paginas']) || $dados['numero_paginas'] < 1) {
            $erros[] = 'Número de páginas deve ser um número positivo';
        }
    }
    
    // Validar preço
    if (!empty($dados['preco'])) {
        if (!is_numeric($dados['preco']) || $dados['preco'] < 0) {
            $erros[] = 'Preço deve ser um valor positivo';
        }
    }
    
    return [
        'valido' => empty($erros),
        'erro' => implode('; ', $erros)
    ];
}

function validarISBN13($isbn) {
    $isbn = preg_replace('/[^0-9]/', '', $isbn);
    if (strlen($isbn) !== 13) return false;
    
    $sum = 0;
    for ($i = 0; $i < 12; $i++) {
        $sum += (int)$isbn[$i] * (($i % 2 === 0) ? 1 : 3);
    }
    
    $checkDigit = (10 - ($sum % 10)) % 10;
    return $checkDigit === (int)$isbn[12];
}

function validarISBN10($isbn) {
    $isbn = preg_replace('/[^0-9X]/', '', $isbn);
    if (strlen($isbn) !== 10) return false;
    
    $sum = 0;
    for ($i = 0; $i < 9; $i++) {
        $sum += (int)$isbn[$i] * (10 - $i);
    }
    
    $checkDigit = $isbn[9];
    if ($checkDigit === 'X') $checkDigit = 10;
    else $checkDigit = (int)$checkDigit;
    
    return ($sum + $checkDigit) % 11 === 0;
}
?>
```

### Associar Autores ao Livro
```php
<?php
function associarAutoresLivro($pdo, $livro_id, $autores) {
    foreach ($autores as $autor) {
        $autor_id = $autor['id'];
        $tipo_participacao = $autor['tipo'] ?? 'Autor';
        
        $stmt = $pdo->prepare("
            INSERT INTO livros_autores (livro_id, autor_id, tipo_participacao)
            VALUES (?, ?, ?)
            ON CONFLICT (livro_id, autor_id, tipo_participacao) DO NOTHING
        ");
        
        $stmt->execute([$livro_id, $autor_id, $tipo_participacao]);
    }
}

function associarTagsLivro($pdo, $livro_id, $tags) {
    foreach ($tags as $tag_nome) {
        // Criar tag se não existir
        $stmt = $pdo->prepare("
            INSERT INTO tags (nome) 
            VALUES (?) 
            ON CONFLICT (nome) DO NOTHING
        ");
        $stmt->execute([$tag_nome]);
        
        // Buscar ID da tag
        $stmt = $pdo->prepare("SELECT id FROM tags WHERE nome = ?");
        $stmt->execute([$tag_nome]);
        $tag_id = $stmt->fetchColumn();
        
        // Associar tag ao livro
        $stmt = $pdo->prepare("
            INSERT INTO livros_tags (livro_id, tag_id)
            VALUES (?, ?)
            ON CONFLICT (livro_id, tag_id) DO NOTHING
        ");
        $stmt->execute([$livro_id, $tag_id]);
    }
}
?>
```

## 📝 3. Formulário HTML de Cadastro

### Formulário Completo
```html
<!-- cadastro_livro.php -->
<form method="POST" action="processar_cadastro_livro.php" enctype="multipart/form-data">
    <fieldset>
        <legend>Informações Básicas</legend>
        
        <div class="form-group">
            <label for="titulo">Título*:</label>
            <input type="text" id="titulo" name="titulo" required maxlength="300">
        </div>
        
        <div class="form-group">
            <label for="subtitulo">Subtítulo:</label>
            <input type="text" id="subtitulo" name="subtitulo" maxlength="300">
        </div>
        
        <div class="form-group">
            <label for="descricao">Descrição:</label>
            <textarea id="descricao" name="descricao" rows="5"></textarea>
        </div>
    </fieldset>

    <fieldset>
        <legend>Identificação</legend>
        
        <div class="form-row">
            <div class="form-group">
                <label for="isbn_13">ISBN-13:</label>
                <input type="text" id="isbn_13" name="isbn_13" pattern="[0-9]{3}-?[0-9]{1}-?[0-9]{3}-?[0-9]{5}-?[0-9]{1}">
            </div>
            
            <div class="form-group">
                <label for="isbn_10">ISBN-10:</label>
                <input type="text" id="isbn_10" name="isbn_10" pattern="[0-9]{1}-?[0-9]{3}-?[0-9]{5}-?[0-9X]{1}">
            </div>
        </div>
    </fieldset>

    <fieldset>
        <legend>Detalhes da Publicação</legend>
        
        <div class="form-row">
            <div class="form-group">
                <label for="data_publicacao">Data de Publicação:</label>
                <input type="date" id="data_publicacao" name="data_publicacao">
            </div>
            
            <div class="form-group">
                <label for="numero_paginas">Número de Páginas:</label>
                <input type="number" id="numero_paginas" name="numero_paginas" min="1">
            </div>
        </div>
        
        <div class="form-row">
            <div class="form-group">
                <label for="idioma">Idioma:</label>
                <select id="idioma" name="idioma">
                    <option value="Português">Português</option>
                    <option value="Inglês">Inglês</option>
                    <option value="Espanhol">Espanhol</option>
                    <option value="Francês">Francês</option>
                    <option value="Alemão">Alemão</option>
                    <option value="Italiano">Italiano</option>
                    <option value="Outro">Outro</option>
                </select>
            </div>
            
            <div class="form-group">
                <label for="preco">Preço (R$):</label>
                <input type="number" id="preco" name="preco" min="0" step="0.01">
            </div>
        </div>
    </fieldset>

    <fieldset>
        <legend>Classificação</legend>
        
        <div class="form-group">
            <label for="categoria_id">Categoria:</label>
            <select id="categoria_id" name="categoria_id">
                <option value="">Selecione uma categoria</option>
                <?php
                // Carregar categorias do banco
                $stmt = $pdo->query("SELECT id, nome FROM categorias ORDER BY nome");
                while ($categoria = $stmt->fetch()) {
                    echo "<option value='{$categoria['id']}'>{$categoria['nome']}</option>";
                }
                ?>
            </select>
        </div>
        
        <div class="form-group">
            <label for="editora_id">Editora:</label>
            <select id="editora_id" name="editora_id">
                <option value="">Selecione uma editora</option>
                <?php
                // Carregar editoras do banco
                $stmt = $pdo->query("SELECT id, nome FROM editoras ORDER BY nome");
                while ($editora = $stmt->fetch()) {
                    echo "<option value='{$editora['id']}'>{$editora['nome']}</option>";
                }
                ?>
            </select>
        </div>
    </fieldset>

    <fieldset>
        <legend>Autores</legend>
        
        <div id="autores-container">
            <div class="autor-item">
                <select name="autores[0][id]" class="autor-select">
                    <option value="">Selecione um autor</option>
                    <?php
                    // Carregar autores do banco
                    $stmt = $pdo->query("SELECT id, nome FROM autores ORDER BY nome");
                    while ($autor = $stmt->fetch()) {
                        echo "<option value='{$autor['id']}'>{$autor['nome']}</option>";
                    }
                    ?>
                </select>
                
                <select name="autores[0][tipo]" class="tipo-select">
                    <option value="Autor">Autor</option>
                    <option value="Co-autor">Co-autor</option>
                    <option value="Organizador">Organizador</option>
                    <option value="Tradutor">Tradutor</option>
                    <option value="Ilustrador">Ilustrador</option>
                </select>
                
                <button type="button" onclick="removerAutor(this)">Remover</button>
            </div>
        </div>
        
        <button type="button" onclick="adicionarAutor()">+ Adicionar Autor</button>
    </fieldset>

    <fieldset>
        <legend>Tags</legend>
        
        <div class="form-group">
            <label for="tags">Tags (separadas por vírgula):</label>
            <input type="text" id="tags" name="tags" placeholder="ficção, aventura, clássico">
            <small>Use vírgulas para separar múltiplas tags</small>
        </div>
    </fieldset>

    <fieldset>
        <legend>Capa do Livro</legend>
        
        <div class="form-group">
            <label for="capa">Upload da Capa:</label>
            <input type="file" id="capa" name="capa" accept="image/jpeg,image/png,image/webp">
            <small>Formatos aceitos: JPG, PNG, WebP. Tamanho máximo: 2MB</small>
        </div>
        
        <div class="form-group">
            <label for="capa_url">Ou URL da Capa:</label>
            <input type="url" id="capa_url" name="capa_url" placeholder="https://exemplo.com/capa.jpg">
        </div>
    </fieldset>

    <div class="form-actions">
        <button type="submit" name="action" value="salvar">Cadastrar Livro</button>
        <button type="submit" name="action" value="salvar_continuar">Salvar e Continuar</button>
        <button type="reset">Limpar Formulário</button>
        <a href="listar_livros.php" class="btn-cancelar">Cancelar</a>
    </div>
</form>

<script>
let autorIndex = 1;

function adicionarAutor() {
    const container = document.getElementById('autores-container');
    const novoAutor = document.querySelector('.autor-item').cloneNode(true);
    
    // Atualizar names dos inputs
    novoAutor.querySelector('.autor-select').name = `autores[${autorIndex}][id]`;
    novoAutor.querySelector('.tipo-select').name = `autores[${autorIndex}][tipo]`;
    
    // Limpar valores
    novoAutor.querySelector('.autor-select').selectedIndex = 0;
    novoAutor.querySelector('.tipo-select').selectedIndex = 0;
    
    container.appendChild(novoAutor);
    autorIndex++;
}

function removerAutor(button) {
    const container = document.getElementById('autores-container');
    if (container.children.length > 1) {
        button.parentNode.remove();
    }
}

// Validação de ISBN em tempo real
document.getElementById('isbn_13').addEventListener('blur', function() {
    const isbn = this.value.replace(/[^0-9]/g, '');
    if (isbn && !validarISBN13(isbn)) {
        this.setCustomValidity('ISBN-13 inválido');
    } else {
        this.setCustomValidity('');
    }
});

document.getElementById('isbn_10').addEventListener('blur', function() {
    const isbn = this.value.replace(/[^0-9X]/g, '');
    if (isbn && !validarISBN10(isbn)) {
        this.setCustomValidity('ISBN-10 inválido');
    } else {
        this.setCustomValidity('');
    }
});
</script>
```

## 📁 4. Upload de Capas

### Código PHP para Upload de Imagens
```php
<?php
function processarUploadCapa($arquivo_upload) {
    $upload_dir = 'uploads/capas/';
    $tipos_permitidos = ['image/jpeg', 'image/png', 'image/webp'];
    $tamanho_max = 2 * 1024 * 1024; // 2MB
    
    // Verificar se upload foi feito
    if (!isset($arquivo_upload) || $arquivo_upload['error'] !== UPLOAD_ERR_OK) {
        return ['sucesso' => false, 'erro' => 'Erro no upload do arquivo'];
    }
    
    // Verificar tipo do arquivo
    $finfo = finfo_open(FILEINFO_MIME_TYPE);
    $tipo_arquivo = finfo_file($finfo, $arquivo_upload['tmp_name']);
    finfo_close($finfo);
    
    if (!in_array($tipo_arquivo, $tipos_permitidos)) {
        return ['sucesso' => false, 'erro' => 'Tipo de arquivo não permitido'];
    }
    
    // Verificar tamanho
    if ($arquivo_upload['size'] > $tamanho_max) {
        return ['sucesso' => false, 'erro' => 'Arquivo muito grande (máximo 2MB)'];
    }
    
    // Gerar nome único para o arquivo
    $extensao = pathinfo($arquivo_upload['name'], PATHINFO_EXTENSION);
    $nome_arquivo = uniqid('capa_') . '.' . $extensao;
    $caminho_completo = $upload_dir . $nome_arquivo;
    
    // Criar diretório se não existir
    if (!is_dir($upload_dir)) {
        mkdir($upload_dir, 0755, true);
    }
    
    // Mover arquivo
    if (move_uploaded_file($arquivo_upload['tmp_name'], $caminho_completo)) {
        // Redimensionar imagem se necessário
        redimensionarCapa($caminho_completo);
        
        return [
            'sucesso' => true,
            'url' => $caminho_completo,
            'nome_arquivo' => $nome_arquivo
        ];
    } else {
        return ['sucesso' => false, 'erro' => 'Erro ao salvar arquivo'];
    }
}

function redimensionarCapa($caminho_arquivo) {
    $info = getimagesize($caminho_arquivo);
    if (!$info) return false;
    
    $largura_max = 300;
    $altura_max = 400;
    
    [$largura_original, $altura_original, $tipo] = $info;
    
    // Calcular novas dimensões mantendo proporção
    $ratio = min($largura_max / $largura_original, $altura_max / $altura_original);
    
    if ($ratio >= 1) return true; // Não precisa redimensionar
    
    $nova_largura = (int)($largura_original * $ratio);
    $nova_altura = (int)($altura_original * $ratio);
    
    // Criar imagem a partir do arquivo
    switch ($tipo) {
        case IMAGETYPE_JPEG:
            $imagem_original = imagecreatefromjpeg($caminho_arquivo);
            break;
        case IMAGETYPE_PNG:
            $imagem_original = imagecreatefrompng($caminho_arquivo);
            break;
        case IMAGETYPE_WEBP:
            $imagem_original = imagecreatefromwebp($caminho_arquivo);
            break;
        default:
            return false;
    }
    
    // Criar nova imagem redimensionada
    $nova_imagem = imagecreatetruecolor($nova_largura, $nova_altura);
    
    // Manter transparência para PNG
    if ($tipo == IMAGETYPE_PNG) {
        imagealphablending($nova_imagem, false);
        imagesavealpha($nova_imagem, true);
    }
    
    // Redimensionar
    imagecopyresampled(
        $nova_imagem, $imagem_original,
        0, 0, 0, 0,
        $nova_largura, $nova_altura,
        $largura_original, $altura_original
    );
    
    // Salvar imagem redimensionada
    switch ($tipo) {
        case IMAGETYPE_JPEG:
            imagejpeg($nova_imagem, $caminho_arquivo, 85);
            break;
        case IMAGETYPE_PNG:
            imagepng($nova_imagem, $caminho_arquivo, 8);
            break;
        case IMAGETYPE_WEBP:
            imagewebp($nova_imagem, $caminho_arquivo, 85);
            break;
    }
    
    // Liberar memória
    imagedestroy($imagem_original);
    imagedestroy($nova_imagem);
    
    return true;
}
?>
```

## 📖 5. Buscar Livros Cadastrados

### Buscar Livro Completo por ID
```php
<?php
function buscarLivroCompleto($pdo, $livro_id) {
    $stmt = $pdo->prepare("
        SELECT 
            l.*,
            c.nome as categoria_nome,
            c.cor as categoria_cor,
            e.nome as editora_nome,
            e.website as editora_website,
            u.nome as usuario_cadastro_nome,
            -- Estatísticas
            COALESCE(AVG(av.nota), 0) as media_avaliacoes,
            COUNT(DISTINCT av.id) as total_avaliacoes,
            COUNT(DISTINCT le.id) as total_leituras
        FROM livros l
        LEFT JOIN categorias c ON l.categoria_id = c.id
        LEFT JOIN editoras e ON l.editora_id = e.id
        LEFT JOIN usuarios u ON l.usuario_cadastro_id = u.id
        LEFT JOIN avaliacoes av ON l.id = av.livro_id
        LEFT JOIN leituras le ON l.id = le.livro_id
        WHERE l.id = ? AND l.ativo = true
        GROUP BY l.id, c.nome, c.cor, e.nome, e.website, u.nome
    ");
    
    $stmt->execute([$livro_id]);
    $livro = $stmt->fetch();
    
    if (!$livro) {
        return null;
    }
    
    // Buscar autores do livro
    $stmt = $pdo->prepare("
        SELECT a.id, a.nome, a.nacionalidade, la.tipo_participacao
        FROM autores a
        INNER JOIN livros_autores la ON a.id = la.autor_id
        WHERE la.livro_id = ?
        ORDER BY a.nome
    ");
    
    $stmt->execute([$livro_id]);
    $livro['autores'] = $stmt->fetchAll();
    
    // Buscar tags do livro
    $stmt = $pdo->prepare("
        SELECT t.id, t.nome, t.cor
        FROM tags t
        INNER JOIN livros_tags lt ON t.id = lt.tag_id
        WHERE lt.livro_id = ?
        ORDER BY t.nome
    ");
    
    $stmt->execute([$livro_id]);
    $livro['tags'] = $stmt->fetchAll();
    
    return $livro;
}
?>
```

## ✏️ 6. Editar Livros Existentes

### Código PHP para Edição
```php
<?php
function editarLivro($pdo, $livro_id, $dados_livro, $usuario_id) {
    try {
        $pdo->beginTransaction();
        
        // Verificar se o livro existe e se o usuário tem permissão
        $stmt = $pdo->prepare("
            SELECT usuario_cadastro_id 
            FROM livros 
            WHERE id = ? AND ativo = true
        ");
        $stmt->execute([$livro_id]);
        $livro_atual = $stmt->fetch();
        
        if (!$livro_atual) {
            throw new Exception('Livro não encontrado');
        }
        
        // Verificar permissão (admin ou dono do cadastro)
        if ($livro_atual['usuario_cadastro_id'] !== $usuario_id && !isAdmin($usuario_id)) {
            throw new Exception('Sem permissão para editar este livro');
        }
        
        // Validar dados
        $validacao = validarDadosLivro($dados_livro);
        if (!$validacao['valido']) {
            throw new Exception($validacao['erro']);
        }
        
        // Atualizar dados do livro
        $stmt = $pdo->prepare("
            UPDATE livros SET 
                titulo = ?, subtitulo = ?, descricao = ?, 
                isbn_10 = ?, isbn_13 = ?, data_publicacao = ?,
                numero_paginas = ?, idioma = ?, capa_url = ?, preco = ?,
                categoria_id = ?, editora_id = ?,
                updated_at = CURRENT_TIMESTAMP
            WHERE id = ?
        ");
        
        $stmt->execute([
            $dados_livro['titulo'],
            $dados_livro['subtitulo'] ?? null,
            $dados_livro['descricao'] ?? null,
            $dados_livro['isbn_10'] ?? null,
            $dados_livro['isbn_13'] ?? null,
            $dados_livro['data_publicacao'] ?? null,
            $dados_livro['numero_paginas'] ?? null,
            $dados_livro['idioma'] ?? 'Português',
            $dados_livro['capa_url'] ?? null,
            $dados_livro['preco'] ?? null,
            $dados_livro['categoria_id'] ?? null,
            $dados_livro['editora_id'] ?? null,
            $livro_id
        ]);
        
        // Atualizar autores
        if (isset($dados_livro['autores'])) {
            // Remover associações atuais
            $stmt = $pdo->prepare("DELETE FROM livros_autores WHERE livro_id = ?");
            $stmt->execute([$livro_id]);
            
            // Adicionar novas associações
            associarAutoresLivro($pdo, $livro_id, $dados_livro['autores']);
        }
        
        // Atualizar tags
        if (isset($dados_livro['tags'])) {
            // Remover tags atuais
            $stmt = $pdo->prepare("DELETE FROM livros_tags WHERE livro_id = ?");
            $stmt->execute([$livro_id]);
            
            // Adicionar novas tags
            associarTagsLivro($pdo, $livro_id, $dados_livro['tags']);
        }
        
        $pdo->commit();
        
        return [
            'sucesso' => true,
            'livro' => buscarLivroCompleto($pdo, $livro_id),
            'mensagem' => 'Livro atualizado com sucesso!'
        ];
        
    } catch (Exception $e) {
        $pdo->rollBack();
        return ['sucesso' => false, 'erro' => $e->getMessage()];
    }
}
?>
```

## 🗑️ 7. Exclusão de Livros (Soft Delete)

### Código PHP para Exclusão Segura
```php
<?php
function excluirLivro($pdo, $livro_id, $usuario_id) {
    try {
        // Verificar permissões
        $stmt = $pdo->prepare("
            SELECT usuario_cadastro_id, titulo
            FROM livros 
            WHERE id = ? AND ativo = true
        ");
        $stmt->execute([$livro_id]);
        $livro = $stmt->fetch();
        
        if (!$livro) {
            return ['sucesso' => false, 'erro' => 'Livro não encontrado'];
        }
        
        if ($livro['usuario_cadastro_id'] !== $usuario_id && !isAdmin($usuario_id)) {
            return ['sucesso' => false, 'erro' => 'Sem permissão para excluir este livro'];
        }
        
        // Soft delete - marcar como inativo
        $stmt = $pdo->prepare("
            UPDATE livros 
            SET ativo = false, updated_at = CURRENT_TIMESTAMP
            WHERE id = ?
        ");
        $stmt->execute([$livro_id]);
        
        return [
            'sucesso' => true,
            'mensagem' => "Livro '{$livro['titulo']}' foi removido com sucesso"
        ];
        
    } catch (Exception $e) {
        return ['sucesso' => false, 'erro' => $e->getMessage()];
    }
}

function restaurarLivro($pdo, $livro_id, $usuario_id) {
    if (!isAdmin($usuario_id)) {
        return ['sucesso' => false, 'erro' => 'Apenas administradores podem restaurar livros'];
    }
    
    try {
        $stmt = $pdo->prepare("
            UPDATE livros 
            SET ativo = true, updated_at = CURRENT_TIMESTAMP
            WHERE id = ?
        ");
        $stmt->execute([$livro_id]);
        
        if ($stmt->rowCount() > 0) {
            return ['sucesso' => true, 'mensagem' => 'Livro restaurado com sucesso'];
        } else {
            return ['sucesso' => false, 'erro' => 'Livro não encontrado'];
        }
        
    } catch (Exception $e) {
        return ['sucesso' => false, 'erro' => $e->getMessage()];
    }
}
?>
```

## 📊 8. Consultas Úteis para Relatórios

### Estatísticas de Cadastro
```sql
-- Livros mais recentes
SELECT l.titulo, l.created_at, u.nome as cadastrado_por
FROM livros l
INNER JOIN usuarios u ON l.usuario_cadastro_id = u.id
WHERE l.ativo = true
ORDER BY l.created_at DESC
LIMIT 10;

-- Livros por categoria
SELECT 
    c.nome as categoria,
    COUNT(l.id) as total_livros,
    AVG(l.numero_paginas) as media_paginas
FROM categorias c
LEFT JOIN livros l ON c.id = l.categoria_id AND l.ativo = true
GROUP BY c.id, c.nome
ORDER BY total_livros DESC;

-- Autores mais produtivos
SELECT 
    a.nome,
    COUNT(la.livro_id) as total_livros,
    STRING_AGG(DISTINCT la.tipo_participacao, ', ') as tipos_participacao
FROM autores a
INNER JOIN livros_autores la ON a.id = la.autor_id
INNER JOIN livros l ON la.livro_id = l.id AND l.ativo = true
GROUP BY a.id, a.nome
ORDER BY total_livros DESC;
```

## 🚀 Próximos Passos

Após implementar o cadastro de livros:
1. Configure o [Tutorial 4: Gerenciamento de Autores](04-gerenciamento-autores.md)
2. Implemente o [Tutorial 6: Sistema de Avaliações](06-sistema-avaliacoes.md)
3. Desenvolva interfaces de listagem e busca

---

💡 **Dica**: Sempre valide os dados antes de inserir no banco e mantenha logs das alterações para auditoria.