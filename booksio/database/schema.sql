-- Sistema de Cadastro e Gerenciamento de Livros
-- Schema do Banco de Dados PostgreSQL
-- Criado em: 17 de setembro de 2025

-- Ativar extensões necessárias
CREATE EXTENSION IF NOT EXISTS "uuid-ossp"; -- UUID generation
CREATE EXTENSION IF NOT EXISTS "pg_trgm";   -- Trigram indexes for full-text search
CREATE EXTENSION IF NOT EXISTS "pgcrypto";  -- Cryptographic functions for token hashing

-- Tabela de usuários
CREATE TABLE usuarios (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(100) NOT NULL,
    email VARCHAR(150) UNIQUE NOT NULL,
    senha_hash VARCHAR(255) NOT NULL,
    data_cadastro TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    data_ultimo_login TIMESTAMP,
    ativo BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de categorias
CREATE TABLE categorias (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(100) NOT NULL UNIQUE,
    descricao TEXT,
    cor VARCHAR(7) DEFAULT '#007bff', -- Cor hexadecimal para exibição
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de autores
CREATE TABLE autores (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(150) NOT NULL,
    biografia TEXT,
    data_nascimento DATE,
    data_morte DATE,
    nacionalidade VARCHAR(50),
    foto_url VARCHAR(500),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de editoras
CREATE TABLE editoras (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(150) NOT NULL,
    endereco TEXT,
    telefone VARCHAR(20),
    email VARCHAR(150),
    website VARCHAR(200),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de livros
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
    categoria_id UUID REFERENCES categorias(id) ON DELETE SET NULL,
    editora_id UUID REFERENCES editoras(id) ON DELETE SET NULL,
    usuario_cadastro_id UUID REFERENCES usuarios(id) ON DELETE SET NULL,
    ativo BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de relacionamento livros-autores (muitos para muitos)
CREATE TABLE livros_autores (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    autor_id UUID REFERENCES autores(id) ON DELETE CASCADE,
    tipo_participacao VARCHAR(50) DEFAULT 'Autor', -- Autor, Co-autor, Organizador, Tradutor, etc.
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(livro_id, autor_id, tipo_participacao)
);

-- Tabela de avaliações de livros
CREATE TABLE avaliacoes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    nota INTEGER CHECK (nota >= 1 AND nota <= 5),
    comentario TEXT,
    data_avaliacao TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(livro_id, usuario_id) -- Um usuário pode avaliar um livro apenas uma vez
);

-- Tabela de leituras (registro de livros lidos pelos usuários)
CREATE TABLE leituras (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    status VARCHAR(20) DEFAULT 'Não lido' CHECK (status IN ('Não lido', 'Lendo', 'Lido', 'Abandonado', 'Para ler')),
    data_inicio DATE,
    data_fim DATE,
    progresso INTEGER DEFAULT 0 CHECK (progresso >= 0 AND progresso <= 100), -- Porcentagem de progresso
    notas_pessoais TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(usuario_id, livro_id)
);

-- Tabela de sessões de usuário para controle de login
-- SECURITY: token_hash stores SHA-256 hash of session token, never plaintext
CREATE TABLE sessoes_usuario (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    token_hash VARCHAR(64) NOT NULL UNIQUE, -- SHA-256 hash of session token
    token_selector VARCHAR(32) NOT NULL UNIQUE, -- Public identifier for the session
    ip_address VARCHAR(45),
    user_agent TEXT,
    data_criacao TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    data_expiracao TIMESTAMP NOT NULL,
    ativa BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de tags para classificação adicional
CREATE TABLE tags (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nome VARCHAR(50) NOT NULL UNIQUE,
    cor VARCHAR(7) DEFAULT '#6c757d',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Tabela de relacionamento livros-tags (muitos para muitos)
CREATE TABLE livros_tags (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    tag_id UUID REFERENCES tags(id) ON DELETE CASCADE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(livro_id, tag_id)
);

-- Tabela de favoritos dos usuários
CREATE TABLE favoritos (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    usuario_id UUID REFERENCES usuarios(id) ON DELETE CASCADE,
    livro_id UUID REFERENCES livros(id) ON DELETE CASCADE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(usuario_id, livro_id)
);

-- Índices para otimização de performance
CREATE INDEX idx_usuarios_email ON usuarios(email);
CREATE INDEX idx_usuarios_ativo ON usuarios(ativo);
CREATE INDEX idx_livros_categoria ON livros(categoria_id);
CREATE INDEX idx_livros_editora ON livros(editora_id);
CREATE INDEX idx_livros_titulo ON livros(titulo);
CREATE INDEX idx_livros_isbn ON livros(isbn_13);
CREATE INDEX idx_livros_ativo ON livros(ativo);
CREATE INDEX idx_avaliacoes_livro ON avaliacoes(livro_id);
CREATE INDEX idx_avaliacoes_usuario ON avaliacoes(usuario_id);
CREATE INDEX idx_avaliacoes_nota ON avaliacoes(nota);
CREATE INDEX idx_leituras_usuario ON leituras(usuario_id);
CREATE INDEX idx_leituras_status ON leituras(status);
CREATE INDEX idx_sessoes_token_hash ON sessoes_usuario(token_hash);
CREATE INDEX idx_sessoes_token_selector ON sessoes_usuario(token_selector);
CREATE INDEX idx_sessoes_expiracao ON sessoes_usuario(data_expiracao);
CREATE INDEX idx_sessoes_usuario ON sessoes_usuario(usuario_id);
CREATE INDEX idx_livros_autores_livro ON livros_autores(livro_id);
CREATE INDEX idx_livros_autores_autor ON livros_autores(autor_id);
-- Additional performance indexes for junction and activity tables
CREATE INDEX idx_livros_tags_livro ON livros_tags(livro_id);
CREATE INDEX idx_livros_tags_tag ON livros_tags(tag_id);
CREATE INDEX idx_livros_tags_composite ON livros_tags(livro_id, tag_id);
CREATE INDEX idx_favoritos_usuario ON favoritos(usuario_id);
CREATE INDEX idx_favoritos_livro ON favoritos(livro_id);
CREATE INDEX idx_favoritos_composite ON favoritos(usuario_id, livro_id);
CREATE INDEX idx_favoritos_created_at ON favoritos(created_at DESC);
-- Activity pattern indexes for better performance
CREATE INDEX idx_leituras_status_usuario ON leituras(status, usuario_id);
CREATE INDEX idx_leituras_data_fim ON leituras(data_fim DESC) WHERE data_fim IS NOT NULL;
CREATE INDEX idx_leituras_progresso ON leituras(progresso) WHERE progresso > 0;
CREATE INDEX idx_avaliacoes_data ON avaliacoes(data_avaliacao DESC);
CREATE INDEX idx_avaliacoes_nota_livro ON avaliacoes(nota, livro_id);
-- Composite index for book search and filtering
CREATE INDEX idx_livros_categoria_ativo_data ON livros(categoria_id, ativo, data_publicacao DESC);
CREATE INDEX idx_livros_editora_ativo ON livros(editora_id, ativo) WHERE ativo = true;
-- Full-text search indexes for book content
CREATE INDEX idx_livros_titulo_trgm ON livros USING gin (titulo gin_trgm_ops);
CREATE INDEX idx_livros_descricao_trgm ON livros USING gin (descricao gin_trgm_ops);
CREATE INDEX idx_autores_nome_trgm ON autores USING gin (nome gin_trgm_ops);
-- Date-based indexes for reporting queries
CREATE INDEX idx_usuarios_data_cadastro ON usuarios(data_cadastro DESC);
CREATE INDEX idx_leituras_data_inicio ON leituras(data_inicio DESC) WHERE data_inicio IS NOT NULL;
CREATE INDEX idx_avaliacoes_mes_ano ON avaliacoes(EXTRACT(YEAR FROM data_avaliacao), EXTRACT(MONTH FROM data_avaliacao));
CREATE INDEX idx_leituras_mes_ano ON leituras(EXTRACT(YEAR FROM data_fim), EXTRACT(MONTH FROM data_fim)) WHERE data_fim IS NOT NULL;

-- Triggers para atualizar updated_at automaticamente
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_usuarios_updated_at BEFORE UPDATE ON usuarios FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_categorias_updated_at BEFORE UPDATE ON categorias FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_autores_updated_at BEFORE UPDATE ON autores FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_editoras_updated_at BEFORE UPDATE ON editoras FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_livros_updated_at BEFORE UPDATE ON livros FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_avaliacoes_updated_at BEFORE UPDATE ON avaliacoes FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_leituras_updated_at BEFORE UPDATE ON leituras FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
-- Add missing triggers for newly added updated_at fields
CREATE TRIGGER update_livros_autores_updated_at BEFORE UPDATE ON livros_autores FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_sessoes_usuario_updated_at BEFORE UPDATE ON sessoes_usuario FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_tags_updated_at BEFORE UPDATE ON tags FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_livros_tags_updated_at BEFORE UPDATE ON livros_tags FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_favoritos_updated_at BEFORE UPDATE ON favoritos FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();