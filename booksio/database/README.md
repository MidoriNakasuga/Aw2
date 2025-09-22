# Sistema de Cadastro e Gerenciamento de Livros - Documentação do Banco de Dados

## Visão Geral

Este documento apresenta a documentação completa do banco de dados para o Sistema de Cadastro e Gerenciamento de Livros, desenvolvido em PHP com PostgreSQL. O sistema oferece funcionalidades completas para gerenciar livros, autores, categorias, usuários e suas interações.

## Características Principais do Sistema

- **Autenticação de usuários** com sistema de sessões seguro
- **Gerenciamento completo de livros** com informações detalhadas
- **Sistema de autores e editoras** com relacionamentos flexíveis
- **Categorização** e **sistema de tags** para organização
- **Sistema de avaliações** (notas de 1 a 5 estrelas)
- **Controle de leituras** com status e progresso
- **Sistema de favoritos** para cada usuário
- **Views otimizadas** para consultas complexas
- **Índices** para alta performance
- **Triggers automáticos** para auditoria

## Arquitetura do Banco de Dados

### Tecnologia
- **SGBD**: PostgreSQL 12+
- **Extensões**: uuid-ossp (para chaves primárias UUID)
- **Codificação**: UTF-8
- **Idioma**: Português (Brasil)

### Padrões de Design
- Uso de **UUIDs** como chaves primárias para escalabilidade
- **Soft delete** com campo `ativo` quando aplicável
- Campos de **auditoria** (`created_at`, `updated_at`)
- **Relacionamentos com integridade referencial**
- **Constraints** para validação de dados
- **Índices estratégicos** para performance

## Estrutura das Tabelas

### 1. Tabela `usuarios`
Armazena informações dos usuários do sistema.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `nome` (VARCHAR(100)) - Nome completo do usuário
- `email` (VARCHAR(150), UNIQUE) - E-mail para login
- `senha_hash` (VARCHAR(255)) - Senha criptografada
- `data_cadastro` (TIMESTAMP) - Data de registro
- `data_ultimo_login` (TIMESTAMP) - Último acesso
- `ativo` (BOOLEAN) - Status do usuário
- `created_at`, `updated_at` - Campos de auditoria

**Relacionamentos:**
- 1:N com `livros` (usuário que cadastrou)
- 1:N com `avaliacoes` (avaliações feitas)
- 1:N com `leituras` (registro de leituras)
- 1:N com `favoritos` (livros favoritos)
- 1:N com `sessoes_usuario` (sessões ativas)

### 2. Tabela `categorias`
Define as categorias dos livros (ficção, não-ficção, etc.).

**Campos:**
- `id` (UUID, PK) - Identificador único
- `nome` (VARCHAR(100), UNIQUE) - Nome da categoria
- `descricao` (TEXT) - Descrição detalhada
- `cor` (VARCHAR(7)) - Cor hexadecimal para interface
- `created_at`, `updated_at` - Campos de auditoria

**Relacionamentos:**
- 1:N com `livros` - Cada livro tem uma categoria

### 3. Tabela `autores`
Armazena informações dos autores dos livros.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `nome` (VARCHAR(150)) - Nome completo do autor
- `biografia` (TEXT) - Biografia do autor
- `data_nascimento`, `data_morte` (DATE) - Datas relevantes
- `nacionalidade` (VARCHAR(50)) - País de origem
- `foto_url` (VARCHAR(500)) - URL da foto do autor
- `created_at`, `updated_at` - Campos de auditoria

**Relacionamentos:**
- N:N com `livros` através da tabela `livros_autores`

### 4. Tabela `editoras`
Informações das editoras dos livros.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `nome` (VARCHAR(150)) - Nome da editora
- `endereco` (TEXT) - Endereço completo
- `telefone` (VARCHAR(20)) - Telefone de contato
- `email` (VARCHAR(150)) - E-mail de contato
- `website` (VARCHAR(200)) - Site da editora
- `created_at`, `updated_at` - Campos de auditoria

**Relacionamentos:**
- 1:N com `livros` - Uma editora pode publicar vários livros

### 5. Tabela `livros` (Principal)
Tabela central que armazena informações dos livros.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `titulo` (VARCHAR(300)) - Título do livro
- `subtitulo` (VARCHAR(300)) - Subtítulo (opcional)
- `descricao` (TEXT) - Sinopse/descrição
- `isbn_10`, `isbn_13` (VARCHAR) - Códigos ISBN
- `data_publicacao` (DATE) - Data de publicação
- `numero_paginas` (INTEGER) - Quantidade de páginas
- `idioma` (VARCHAR(50)) - Idioma da edição
- `capa_url` (VARCHAR(500)) - URL da imagem da capa
- `preco` (DECIMAL(10,2)) - Preço do livro
- `categoria_id` (UUID, FK) - Referência à categoria
- `editora_id` (UUID, FK) - Referência à editora
- `usuario_cadastro_id` (UUID, FK) - Usuário que cadastrou
- `ativo` (BOOLEAN) - Status do livro
- `created_at`, `updated_at` - Campos de auditoria

**Relacionamentos:**
- N:1 com `categorias`
- N:1 com `editoras`
- N:1 com `usuarios` (cadastrante)
- N:N com `autores` via `livros_autores`
- N:N com `tags` via `livros_tags`
- 1:N com `avaliacoes`
- 1:N com `leituras`
- 1:N com `favoritos`

### 6. Tabela `livros_autores`
Relacionamento N:N entre livros e autores.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `livro_id` (UUID, FK) - Referência ao livro
- `autor_id` (UUID, FK) - Referência ao autor
- `tipo_participacao` (VARCHAR(50)) - Tipo: Autor, Co-autor, Tradutor, etc.
- `created_at` - Campo de auditoria

**Constraints:**
- UNIQUE(livro_id, autor_id, tipo_participacao)

### 7. Tabela `avaliacoes`
Sistema de avaliações dos usuários para os livros.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `livro_id` (UUID, FK) - Referência ao livro
- `usuario_id` (UUID, FK) - Referência ao usuário
- `nota` (INTEGER) - Nota de 1 a 5
- `comentario` (TEXT) - Comentário sobre o livro
- `data_avaliacao` (TIMESTAMP) - Data da avaliação
- `created_at`, `updated_at` - Campos de auditoria

**Constraints:**
- CHECK (nota >= 1 AND nota <= 5)
- UNIQUE(livro_id, usuario_id) - Um usuário avalia um livro apenas uma vez

### 8. Tabela `leituras`
Registro de leituras dos usuários.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `usuario_id` (UUID, FK) - Referência ao usuário
- `livro_id` (UUID, FK) - Referência ao livro
- `status` (VARCHAR(20)) - Status: 'Não lido', 'Lendo', 'Lido', 'Abandonado', 'Para ler'
- `data_inicio`, `data_fim` (DATE) - Datas de início e fim da leitura
- `progresso` (INTEGER) - Porcentagem de progresso (0-100)
- `notas_pessoais` (TEXT) - Anotações pessoais do usuário
- `created_at`, `updated_at` - Campos de auditoria

**Constraints:**
- CHECK (progresso >= 0 AND progresso <= 100)
- UNIQUE(usuario_id, livro_id)

### 9. Tabela `sessoes_usuario`
Controle de sessões de login dos usuários.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `usuario_id` (UUID, FK) - Referência ao usuário
- `token_sessao` (VARCHAR(255), UNIQUE) - Token único da sessão
- `ip_address` (VARCHAR(45)) - Endereço IP do usuário
- `user_agent` (TEXT) - Informações do navegador
- `data_criacao` (TIMESTAMP) - Data de criação da sessão
- `data_expiracao` (TIMESTAMP) - Data de expiração
- `ativa` (BOOLEAN) - Status da sessão

### 10. Tabela `tags`
Sistema de tags para classificação adicional.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `nome` (VARCHAR(50), UNIQUE) - Nome da tag
- `cor` (VARCHAR(7)) - Cor hexadecimal
- `created_at` - Campo de auditoria

### 11. Tabela `livros_tags`
Relacionamento N:N entre livros e tags.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `livro_id` (UUID, FK) - Referência ao livro
- `tag_id` (UUID, FK) - Referência à tag
- `created_at` - Campo de auditoria

### 12. Tabela `favoritos`
Lista de livros favoritos de cada usuário.

**Campos:**
- `id` (UUID, PK) - Identificador único
- `usuario_id` (UUID, FK) - Referência ao usuário
- `livro_id` (UUID, FK) - Referência ao livro
- `created_at` - Campo de auditoria

**Constraints:**
- UNIQUE(usuario_id, livro_id)

## Views do Sistema

### 1. `view_livros_completos`
Exibe livros com todas as informações relacionadas, incluindo categoria, editora, média de avaliações e estatísticas de leitura.

### 2. `view_autores_estatisticas`
Mostra autores com contagem total de livros publicados.

### 3. `view_categorias_estatisticas`
Apresenta categorias com estatísticas de livros e média de avaliações.

### 4. `view_usuarios_estatisticas`
Estatísticas detalhadas dos usuários: livros lidos, avaliações, favoritos, etc.

### 5. `view_livros_top_rated`
Lista dos livros mais bem avaliados (com pelo menos 3 avaliações).

### 6. `view_livros_mais_lidos`
Ranking dos livros mais lidos pelos usuários.

### 7. `view_dashboard_usuario`
Dashboard personalizado para cada usuário com resumo de atividades.

### 8. `view_leituras_mensais`
Relatório mensal de leituras para análises estatísticas.

## Índices de Performance

O sistema inclui índices estratégicos para otimizar consultas:

- **Usuários**: email, ativo
- **Livros**: categoria, editora, título, ISBN, ativo
- **Avaliações**: livro, usuário, nota
- **Leituras**: usuário, status
- **Sessões**: token, usuário
- **Relacionamentos**: chaves estrangeiras dos relacionamentos N:N

## Triggers Automáticos

- **update_updated_at**: Atualiza automaticamente o campo `updated_at` em todas as tabelas relevantes quando há modificação.

## Segurança e Integridade

### Senhas
- Armazenadas como hash usando bcrypt ou similar
- Nunca armazenar senhas em texto plano

### Sessões
- Tokens únicos para cada sessão
- Controle de expiração automática
- Rastreamento de IP e User-Agent

### Integridade Referencial
- Todas as chaves estrangeiras com CASCADE ou SET NULL apropriados
- Constraints de validação em campos críticos
- Índices únicos onde necessário

## Instalação e Configuração

### 1. Pré-requisitos
```bash
PostgreSQL 12+
PHP 8.0+
Extensão php-pgsql
```

### 2. Criação do Banco
```sql
-- Execute os arquivos na ordem:
1. database/schema.sql      -- Estrutura principal
2. database/views.sql       -- Views do sistema
3. database/sample_data.sql -- Dados de exemplo (opcional)
```

### 3. Configuração PHP
```php
// Exemplo de conexão
$host = getenv('PGHOST');
$port = getenv('PGPORT');
$dbname = getenv('PGDATABASE');
$user = getenv('PGUSER');
$password = getenv('PGPASSWORD');

$dsn = "pgsql:host=$host;port=$port;dbname=$dbname";
$pdo = new PDO($dsn, $user, $password);
```

## Manutenção e Backup

### Backup Regular
```bash
# Backup completo
pg_dump -h localhost -U usuario -d nome_banco > backup.sql

# Backup apenas dados
pg_dump -h localhost -U usuario -d nome_banco --data-only > dados.sql
```

### Limpeza de Sessões Expiradas
```sql
-- Execute periodicamente
DELETE FROM sessoes_usuario 
WHERE data_expiracao < CURRENT_TIMESTAMP 
   OR ativa = false;
```

## Consultas Úteis

### Livros mais populares
```sql
SELECT titulo, media_avaliacoes, total_avaliacoes, total_leituras
FROM view_livros_completos
ORDER BY total_leituras DESC, media_avaliacoes DESC
LIMIT 10;
```

### Usuários mais ativos
```sql
SELECT nome, total_livros_lidos, total_avaliacoes
FROM view_usuarios_estatisticas
ORDER BY total_livros_lidos DESC
LIMIT 10;
```

### Relatório mensal
```sql
SELECT ano, mes, total_livros_lidos, usuarios_ativos, media_paginas_lidas
FROM view_leituras_mensais
ORDER BY ano DESC, mes DESC;
```

## Considerações de Performance

1. **Paginação**: Use LIMIT e OFFSET para listas grandes
2. **Índices**: Monitore consultas lentas e adicione índices conforme necessário
3. **Cache**: Implemente cache para consultas frequentes
4. **Análise**: Use EXPLAIN ANALYZE para otimizar consultas complexas

## Extensões Futuras

O banco foi projetado para suportar facilmente:

- Sistema de recomendações
- Integração com APIs externas (Goodreads, etc.)
- Sistema de empréstimos
- Biblioteca virtual/e-books
- Sistema de resenhas mais avançado
- Gamificação (conquistas, pontos)

## Suporte

Para dúvidas sobre a estrutura do banco de dados:
1. Consulte esta documentação
2. Analise as views disponíveis
3. Verifique os índices criados
4. Utilize as consultas de exemplo

---

**Data da Documentação**: 17 de setembro de 2025  
**Versão do Schema**: 1.0  
**Autor**: Sistema de Gerenciamento de Livros