# 👤 Tutorial 1: Cadastro e Login de Usuários

Este tutorial explica como implementar o sistema de autenticação completo, incluindo cadastro, login, logout e gerenciamento de sessões.

## 🎯 O que você vai aprender

- Como cadastrar novos usuários
- Sistema de login seguro com senhas criptografadas
- Gerenciamento de sessões com tokens seguros
- Validação e logout de usuários
- Controle de sessões ativas

## 📋 Pré-requisitos

- Banco de dados configurado com as tabelas `usuarios` e `sessoes_usuario`
- Extensão `pgcrypto` habilitada no PostgreSQL

## 🔧 1. Cadastro de Usuários

### Estrutura da Tabela `usuarios`
```sql
-- Campos principais da tabela usuarios
id UUID PRIMARY KEY DEFAULT uuid_generate_v4()
nome VARCHAR(100) NOT NULL
email VARCHAR(150) UNIQUE NOT NULL  
senha_hash VARCHAR(255) NOT NULL
data_cadastro TIMESTAMP DEFAULT CURRENT_TIMESTAMP
ativo BOOLEAN DEFAULT TRUE
```

### Código PHP para Cadastro
```php
<?php
function cadastrarUsuario($pdo, $nome, $email, $senha) {
    try {
        // Verificar se email já existe
        $stmt = $pdo->prepare("SELECT id FROM usuarios WHERE email = ? AND ativo = true");
        $stmt->execute([$email]);
        
        if ($stmt->fetch()) {
            return ['sucesso' => false, 'erro' => 'E-mail já cadastrado'];
        }
        
        // Validações básicas
        if (strlen($senha) < 6) {
            return ['sucesso' => false, 'erro' => 'Senha deve ter pelo menos 6 caracteres'];
        }
        
        if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
            return ['sucesso' => false, 'erro' => 'E-mail inválido'];
        }
        
        // Criptografar senha
        $senha_hash = password_hash($senha, PASSWORD_DEFAULT);
        
        // Inserir usuário
        $stmt = $pdo->prepare("
            INSERT INTO usuarios (nome, email, senha_hash) 
            VALUES (?, ?, ?) 
            RETURNING id, nome, email, data_cadastro
        ");
        
        $stmt->execute([$nome, $email, $senha_hash]);
        $usuario = $stmt->fetch();
        
        return [
            'sucesso' => true, 
            'usuario' => $usuario,
            'mensagem' => 'Usuário cadastrado com sucesso!'
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro no cadastro: ' . $e->getMessage()];
    }
}

// Exemplo de uso
$resultado = cadastrarUsuario($pdo, 'João Silva', 'joao@email.com', 'minhasenha123');
if ($resultado['sucesso']) {
    echo "Cadastro realizado! ID: " . $resultado['usuario']['id'];
} else {
    echo "Erro: " . $resultado['erro'];
}
?>
```

## 🔐 2. Sistema de Login

### Estrutura da Tabela `sessoes_usuario`
```sql
-- Campos principais da tabela sessoes_usuario
id UUID PRIMARY KEY DEFAULT uuid_generate_v4()
usuario_id UUID REFERENCES usuarios(id)
token_selector VARCHAR(32) NOT NULL
token_hash VARCHAR(64) NOT NULL
data_expiracao TIMESTAMP NOT NULL
ativa BOOLEAN DEFAULT TRUE
```

### Código PHP para Login
```php
<?php
function loginUsuario($pdo, $email, $senha) {
    try {
        // Buscar usuário
        $stmt = $pdo->prepare("
            SELECT id, nome, email, senha_hash 
            FROM usuarios 
            WHERE email = ? AND ativo = true
        ");
        $stmt->execute([$email]);
        $usuario = $stmt->fetch();
        
        if (!$usuario) {
            return ['sucesso' => false, 'erro' => 'E-mail não encontrado'];
        }
        
        // Verificar senha
        if (!password_verify($senha, $usuario['senha_hash'])) {
            return ['sucesso' => false, 'erro' => 'Senha incorreta'];
        }
        
        // Atualizar último login
        $stmt = $pdo->prepare("
            UPDATE usuarios 
            SET data_ultimo_login = CURRENT_TIMESTAMP 
            WHERE id = ?
        ");
        $stmt->execute([$usuario['id']]);
        
        // Criar sessão segura
        $sessao = criarSessaoSegura($pdo, $usuario['id']);
        
        return [
            'sucesso' => true,
            'usuario' => [
                'id' => $usuario['id'],
                'nome' => $usuario['nome'],
                'email' => $usuario['email']
            ],
            'sessao' => $sessao,
            'mensagem' => 'Login realizado com sucesso!'
        ];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro no login: ' . $e->getMessage()];
    }
}

function criarSessaoSegura($pdo, $usuario_id) {
    // Gerar tokens seguros
    $selector = bin2hex(random_bytes(16));
    $token = bin2hex(random_bytes(32));
    
    // Hash do token para armazenar no banco
    $token_hash = hash('sha256', $token);
    
    // Expiração: 30 dias
    $expiracao = date('Y-m-d H:i:s', time() + (30 * 24 * 60 * 60));
    
    // Salvar sessão
    $stmt = $pdo->prepare("
        INSERT INTO sessoes_usuario 
        (usuario_id, token_selector, token_hash, data_expiracao, ip_address, user_agent) 
        VALUES (?, ?, ?, ?, ?, ?)
    ");
    
    $stmt->execute([
        $usuario_id,
        $selector,
        $token_hash,
        $expiracao,
        $_SERVER['REMOTE_ADDR'] ?? null,
        $_SERVER['HTTP_USER_AGENT'] ?? null
    ]);
    
    // Retornar token completo para o cookie
    return [
        'token_completo' => $selector . ':' . $token,
        'expiracao' => $expiracao
    ];
}

// Exemplo de uso
$resultado = loginUsuario($pdo, 'joao@email.com', 'minhasenha123');
if ($resultado['sucesso']) {
    // Salvar token no cookie
    $token = $resultado['sessao']['token_completo'];
    setcookie('auth_token', $token, time() + (30 * 24 * 60 * 60), '/', '', true, true);
    
    echo "Login realizado! Bem-vindo, " . $resultado['usuario']['nome'];
} else {
    echo "Erro: " . $resultado['erro'];
}
?>
```

## 🔍 3. Validação de Sessão

### Código PHP para Validar Sessão Ativa
```php
<?php
function validarSessao($pdo, $token_cookie) {
    try {
        if (empty($token_cookie)) {
            return ['valida' => false, 'erro' => 'Token não fornecido'];
        }
        
        // Dividir selector e token
        $partes = explode(':', $token_cookie);
        if (count($partes) !== 2) {
            return ['valida' => false, 'erro' => 'Token inválido'];
        }
        
        [$selector, $token] = $partes;
        $token_hash = hash('sha256', $token);
        
        // Buscar sessão ativa
        $stmt = $pdo->prepare("
            SELECT s.id, s.usuario_id, s.token_hash, s.data_expiracao,
                   u.nome, u.email
            FROM sessoes_usuario s
            INNER JOIN usuarios u ON s.usuario_id = u.id
            WHERE s.token_selector = ? 
              AND s.ativa = true 
              AND s.data_expiracao > CURRENT_TIMESTAMP
              AND u.ativo = true
        ");
        
        $stmt->execute([$selector]);
        $sessao = $stmt->fetch();
        
        if (!$sessao) {
            return ['valida' => false, 'erro' => 'Sessão expirada ou inválida'];
        }
        
        // Verificar hash do token
        if (!hash_equals($sessao['token_hash'], $token_hash)) {
            return ['valida' => false, 'erro' => 'Token incorreto'];
        }
        
        return [
            'valida' => true,
            'usuario' => [
                'id' => $sessao['usuario_id'],
                'nome' => $sessao['nome'],
                'email' => $sessao['email']
            ],
            'sessao_id' => $sessao['id']
        ];
        
    } catch (PDOException $e) {
        return ['valida' => false, 'erro' => 'Erro na validação: ' . $e->getMessage()];
    }
}

// Middleware para proteger páginas
function verificarAutenticacao($pdo) {
    $token = $_COOKIE['auth_token'] ?? null;
    $validacao = validarSessao($pdo, $token);
    
    if (!$validacao['valida']) {
        header('Location: login.php');
        exit;
    }
    
    return $validacao['usuario'];
}

// Exemplo de uso em página protegida
$usuario_logado = verificarAutenticacao($pdo);
echo "Olá, " . $usuario_logado['nome'] . "!";
?>
```

## 🚪 4. Logout e Invalidação de Sessão

### Código PHP para Logout
```php
<?php
function logoutUsuario($pdo, $token_cookie = null) {
    try {
        // Usar token do cookie se não fornecido
        if ($token_cookie === null) {
            $token_cookie = $_COOKIE['auth_token'] ?? null;
        }
        
        if ($token_cookie) {
            $partes = explode(':', $token_cookie);
            if (count($partes) === 2) {
                $selector = $partes[0];
                
                // Invalidar sessão no banco
                $stmt = $pdo->prepare("
                    UPDATE sessoes_usuario 
                    SET ativa = false, updated_at = CURRENT_TIMESTAMP 
                    WHERE token_selector = ?
                ");
                $stmt->execute([$selector]);
            }
        }
        
        // Limpar cookie
        if (isset($_COOKIE['auth_token'])) {
            setcookie('auth_token', '', time() - 3600, '/', '', true, true);
            unset($_COOKIE['auth_token']);
        }
        
        return ['sucesso' => true, 'mensagem' => 'Logout realizado com sucesso'];
        
    } catch (PDOException $e) {
        return ['sucesso' => false, 'erro' => 'Erro no logout: ' . $e->getMessage()];
    }
}

// Limpeza automática de sessões expiradas
function limparSessoesExpiradas($pdo) {
    try {
        $stmt = $pdo->prepare("
            DELETE FROM sessoes_usuario 
            WHERE data_expiracao < CURRENT_TIMESTAMP 
               OR ativa = false
        ");
        $stmt->execute();
        
        return $stmt->rowCount();
    } catch (PDOException $e) {
        error_log("Erro ao limpar sessões: " . $e->getMessage());
        return 0;
    }
}

// Exemplo de página de logout
if ($_POST['action'] === 'logout') {
    $resultado = logoutUsuario($pdo);
    if ($resultado['sucesso']) {
        header('Location: login.php?msg=logout_sucesso');
        exit;
    }
}
?>
```

## 🔧 5. Formulários HTML de Exemplo

### Formulário de Cadastro
```html
<!-- cadastro.php -->
<form method="POST" action="processar_cadastro.php">
    <div class="form-group">
        <label for="nome">Nome Completo:</label>
        <input type="text" id="nome" name="nome" required maxlength="100">
    </div>
    
    <div class="form-group">
        <label for="email">E-mail:</label>
        <input type="email" id="email" name="email" required maxlength="150">
    </div>
    
    <div class="form-group">
        <label for="senha">Senha:</label>
        <input type="password" id="senha" name="senha" required minlength="6">
    </div>
    
    <div class="form-group">
        <label for="confirmar_senha">Confirmar Senha:</label>
        <input type="password" id="confirmar_senha" name="confirmar_senha" required>
    </div>
    
    <button type="submit">Cadastrar</button>
</form>
```

### Formulário de Login
```html
<!-- login.php -->
<form method="POST" action="processar_login.php">
    <div class="form-group">
        <label for="email">E-mail:</label>
        <input type="email" id="email" name="email" required>
    </div>
    
    <div class="form-group">
        <label for="senha">Senha:</label>
        <input type="password" id="senha" name="senha" required>
    </div>
    
    <div class="form-group">
        <input type="checkbox" id="lembrar" name="lembrar" value="1">
        <label for="lembrar">Manter-me conectado</label>
    </div>
    
    <button type="submit">Entrar</button>
    <a href="cadastro.php">Criar nova conta</a>
</form>
```

## 🛡️ 6. Medidas de Segurança Implementadas

### Proteções Incluídas:
1. **Senhas Criptografadas**: Uso do `password_hash()` do PHP
2. **Tokens Seguros**: Sistema selector + token com hash SHA-256
3. **Proteção contra Timing Attacks**: Uso do `hash_equals()`
4. **Cookies Seguros**: HTTPOnly e Secure flags
5. **Validação de Input**: Filtros e sanitização
6. **Limpeza Automática**: Remoção de sessões expiradas

### Exemplo de Configuração de Segurança:
```php
<?php
// Configurações de segurança para sessões
ini_set('session.cookie_httponly', 1);
ini_set('session.cookie_secure', 1);
ini_set('session.use_strict_mode', 1);

// Headers de segurança
header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: DENY');
header('X-XSS-Protection: 1; mode=block');
?>
```

## 📊 7. Consultas Úteis para Monitoramento

### Usuários Ativos
```sql
-- Contar usuários ativos
SELECT COUNT(*) as total_usuarios_ativos 
FROM usuarios 
WHERE ativo = true;

-- Usuários cadastrados por mês
SELECT 
    EXTRACT(YEAR FROM data_cadastro) as ano,
    EXTRACT(MONTH FROM data_cadastro) as mes,
    COUNT(*) as novos_usuarios
FROM usuarios 
WHERE ativo = true
GROUP BY ano, mes
ORDER BY ano DESC, mes DESC;
```

### Sessões Ativas
```sql
-- Sessões ativas por usuário
SELECT 
    u.nome,
    u.email,
    COUNT(s.id) as sessoes_ativas,
    MAX(s.data_expiracao) as ultima_expiracao
FROM usuarios u
LEFT JOIN sessoes_usuario s ON u.id = s.usuario_id 
    AND s.ativa = true 
    AND s.data_expiracao > CURRENT_TIMESTAMP
WHERE u.ativo = true
GROUP BY u.id, u.nome, u.email
ORDER BY sessoes_ativas DESC;
```

## 🚀 Próximos Passos

Após implementar o sistema de autenticação:
1. Acesse o [Tutorial 2: Gerenciamento de Sessões](02-gerenciamento-sessoes.md)
2. Configure as páginas protegidas do sistema
3. Implemente o sistema de cadastro de livros

---

💡 **Dica**: Execute sempre a limpeza de sessões expiradas em um cron job para manter a performance do banco.