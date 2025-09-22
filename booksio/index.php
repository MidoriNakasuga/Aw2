<?php
/**
 * Sistema de Cadastro e Gerenciamento de Livros
 * Página Principal
 */

// Configuração de headers para evitar cache
header("Cache-Control: no-cache, no-store, must-revalidate");
header("Pragma: no-cache");
header("Expires: 0");

require_once 'config/database.php';

// Teste de conexão com o banco
try {
    $db = new Database();
    $pdo = $db->connect();
    $db_status = "✅ Conexão com banco de dados funcionando!";
    
    // Testar se as tabelas existem
    $stmt = $pdo->query("SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' ORDER BY table_name");
    $tables = $stmt->fetchAll(PDO::FETCH_COLUMN);
    
    if (empty($tables)) {
        $db_setup_message = "⚠️ Banco de dados conectado, mas tabelas não foram criadas. Execute os scripts SQL da pasta database/";
    } else {
        $db_setup_message = "✅ Tabelas encontradas: " . implode(', ', $tables);
    }
    
} catch (Exception $e) {
    $db_status = "❌ Erro na conexão: " . $e->getMessage();
    $db_setup_message = "Para configurar o banco, use o painel Database no Replit e execute os arquivos SQL.";
}
?>

<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Sistema de Gerenciamento de Livros</title>
    <style>
        body {
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            max-width: 1200px;
            margin: 0 auto;
            padding: 20px;
            background-color: #f5f5f5;
            line-height: 1.6;
        }
        .header {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            padding: 30px;
            border-radius: 10px;
            margin-bottom: 30px;
            text-align: center;
        }
        .card {
            background: white;
            padding: 25px;
            border-radius: 8px;
            box-shadow: 0 2px 10px rgba(0,0,0,0.1);
            margin-bottom: 20px;
        }
        .status-box {
            padding: 15px;
            border-radius: 5px;
            margin: 15px 0;
            font-weight: 500;
        }
        .success { background-color: #d4edda; color: #155724; border: 1px solid #c3e6cb; }
        .warning { background-color: #fff3cd; color: #856404; border: 1px solid #ffeaa7; }
        .error { background-color: #f8d7da; color: #721c24; border: 1px solid #f5c6cb; }
        .feature-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
            gap: 20px;
            margin-top: 30px;
        }
        .feature {
            background: white;
            padding: 20px;
            border-radius: 8px;
            box-shadow: 0 2px 5px rgba(0,0,0,0.1);
            border-left: 4px solid #667eea;
        }
        .database-info {
            background: #f8f9fa;
            padding: 20px;
            border-radius: 8px;
            margin: 20px 0;
        }
        .code-block {
            background: #2d3748;
            color: #e2e8f0;
            padding: 15px;
            border-radius: 5px;
            font-family: 'Courier New', monospace;
            font-size: 14px;
            overflow-x: auto;
            margin: 15px 0;
        }
        .setup-steps {
            background: #e6f3ff;
            border-left: 4px solid #2196F3;
            padding: 20px;
            margin: 20px 0;
        }
        .setup-steps h3 {
            color: #1976D2;
            margin-top: 0;
        }
        .step {
            margin: 10px 0;
            padding: 5px 0;
        }
        .btn {
            display: inline-block;
            padding: 10px 20px;
            background: #667eea;
            color: white;
            text-decoration: none;
            border-radius: 5px;
            margin: 5px;
            transition: background 0.3s;
        }
        .btn:hover {
            background: #5a67d8;
        }
        .documentation-link {
            background: #f0f8ff;
            border: 1px solid #b3d9ff;
            padding: 15px;
            border-radius: 5px;
            margin: 15px 0;
        }
    </style>
</head>
<body>
    <div class="header">
        <h1>📚 Sistema de Gerenciamento de Livros</h1>
        <p>Plataforma completa para cadastro e gerenciamento de livros, autores e leituras</p>
    </div>

    <div class="card">
        <h2>🔧 Status do Sistema</h2>
        
        <div class="status-box <?= strpos($db_status, '✅') !== false ? 'success' : 'error' ?>">
            <strong>Banco de Dados:</strong> <?= $db_status ?>
        </div>

        <?php if (isset($db_setup_message)): ?>
        <div class="status-box <?= strpos($db_setup_message, '✅') !== false ? 'success' : 'warning' ?>">
            <?= $db_setup_message ?>
        </div>
        <?php endif; ?>
    </div>

    <div class="setup-steps">
        <h3>🚀 Como Configurar o Sistema</h3>
        <div class="step"><strong>1.</strong> Acesse o painel "Database" no menu lateral do Replit</div>
        <div class="step"><strong>2.</strong> Clique em "Add Database" e escolha PostgreSQL</div>
        <div class="step"><strong>3.</strong> Execute os seguintes arquivos SQL nesta ordem:</div>
        <div class="code-block">
-- 1. Estrutura do banco:
database/schema.sql

-- 2. Views do sistema:
database/views.sql

-- 3. Funções e procedures:
database/procedures.sql

-- 4. Dados de exemplo (opcional):
database/sample_data.sql</div>
        <div class="step"><strong>4.</strong> Recarregue esta página para verificar a instalação</div>
    </div>

    <div class="documentation-link">
        <h3>📖 Documentação Completa</h3>
        <p>Para informações detalhadas sobre a estrutura do banco de dados, consulte:</p>
        <a href="database/README.md" class="btn" target="_blank">Ver Documentação do Banco</a>
    </div>

    <div class="feature-grid">
        <div class="feature">
            <h3>👤 Gestão de Usuários</h3>
            <p>Sistema completo de cadastro e autenticação de usuários com controle de sessões seguro.</p>
        </div>
        
        <div class="feature">
            <h3>📚 Cadastro de Livros</h3>
            <p>Registro detalhado de livros com título, descrição, ISBN, data de publicação e informações editoriais.</p>
        </div>
        
        <div class="feature">
            <h3>✍️ Gerenciamento de Autores</h3>
            <p>Base de dados completa de autores com biografia, nacionalidade e relacionamento com obras.</p>
        </div>
        
        <div class="feature">
            <h3>📂 Sistema de Categorias</h3>
            <p>Organização inteligente por categorias e tags personalizáveis para melhor classificação.</p>
        </div>
        
        <div class="feature">
            <h3>⭐ Avaliações e Reviews</h3>
            <p>Sistema de notas de 1 a 5 estrelas com comentários detalhados dos usuários.</p>
        </div>
        
        <div class="feature">
            <h3>📊 Controle de Leituras</h3>
            <p>Acompanhamento de progresso de leitura com status personalizados e anotações pessoais.</p>
        </div>
        
        <div class="feature">
            <h3>❤️ Lista de Favoritos</h3>
            <p>Sistema de favoritos personalizado para cada usuário guardar seus livros preferidos.</p>
        </div>
        
        <div class="feature">
            <h3>🔍 Busca Avançada</h3>
            <p>Filtros por categoria, autor, avaliação, ano de publicação e busca textual inteligente.</p>
        </div>
    </div>

    <div class="card">
        <h2>🗂️ Estrutura do Banco de Dados</h2>
        <p>O sistema possui uma arquitetura robusta com as seguintes tabelas principais:</p>
        
        <div class="database-info">
            <h4>Tabelas Principais:</h4>
            <ul>
                <li><strong>usuarios</strong> - Cadastro e autenticação de usuários</li>
                <li><strong>livros</strong> - Informações detalhadas dos livros</li>
                <li><strong>autores</strong> - Base de dados de autores</li>
                <li><strong>categorias</strong> - Sistema de categorização</li>
                <li><strong>editoras</strong> - Informações das editoras</li>
                <li><strong>avaliacoes</strong> - Sistema de notas e comentários</li>
                <li><strong>leituras</strong> - Controle de progresso de leitura</li>
                <li><strong>favoritos</strong> - Lista personalizada de favoritos</li>
                <li><strong>tags</strong> - Sistema de tags flexível</li>
                <li><strong>sessoes_usuario</strong> - Controle de sessões seguro</li>
            </ul>
        </div>

        <h4>🔍 Views Otimizadas:</h4>
        <ul>
            <li><strong>view_livros_completos</strong> - Livros com todas as informações relacionadas</li>
            <li><strong>view_usuarios_estatisticas</strong> - Dashboard de estatísticas do usuário</li>
            <li><strong>view_livros_top_rated</strong> - Ranking dos livros mais bem avaliados</li>
            <li><strong>view_categorias_estatisticas</strong> - Estatísticas por categoria</li>
        </ul>

        <h4>⚡ Funções Especializadas:</h4>
        <ul>
            <li><strong>buscar_livros()</strong> - Busca avançada com múltiplos filtros</li>
            <li><strong>recomendar_livros()</strong> - Sistema de recomendações inteligente</li>
            <li><strong>calcular_estatisticas_usuario()</strong> - Métricas detalhadas do usuário</li>
            <li><strong>atualizar_progresso_leitura()</strong> - Controle automático de progresso</li>
        </ul>
    </div>

    <div class="card">
        <h2>💡 Próximos Passos</h2>
        <p>Após configurar o banco de dados, você poderá:</p>
        <ul>
            <li>Desenvolver as interfaces de usuário (páginas PHP/HTML)</li>
            <li>Implementar o sistema de autenticação</li>
            <li>Criar formulários de cadastro de livros e autores</li>
            <li>Implementar as funcionalidades de busca e filtragem</li>
            <li>Desenvolver o sistema de avaliações e comentários</li>
            <li>Criar dashboards de usuário personalizados</li>
        </ul>
    </div>

    <div class="card" style="margin-top: 40px; text-align: center; background: linear-gradient(135deg, #667eea 0%, #764ba2 100%); color: white;">
        <h2>📋 Sistema Pronto para Desenvolvimento!</h2>
        <p>O banco de dados foi projetado seguindo as melhores práticas de desenvolvimento, com estrutura escalável e otimizada para alta performance.</p>
    </div>

</body>
</html>