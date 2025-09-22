-- Dados de exemplo para o Sistema de Cadastro e Gerenciamento de Livros
-- Execute este arquivo após a criação do schema principal

-- Inserir categorias de exemplo
INSERT INTO categorias (nome, descricao, cor) VALUES
('Ficção', 'Livros de ficção e literatura', '#e74c3c'),
('Não-ficção', 'Livros informativos e educacionais', '#3498db'),
('Biografia', 'Biografias e autobiografias', '#f39c12'),
('História', 'Livros sobre história e eventos históricos', '#9b59b6'),
('Ciência', 'Livros científicos e de divulgação científica', '#2ecc71'),
('Tecnologia', 'Livros sobre tecnologia e programação', '#34495e'),
('Romance', 'Livros de romance e relacionamentos', '#e91e63'),
('Mistério', 'Livros de mistério e suspense', '#795548'),
('Fantasia', 'Livros de fantasia e ficção científica', '#ff9800'),
('Autoajuda', 'Livros de desenvolvimento pessoal', '#607d8b');

-- Inserir editoras de exemplo
INSERT INTO editoras (nome, endereco, telefone, email, website) VALUES
('Editora Globo', 'São Paulo, SP', '(11) 1234-5678', 'contato@globo.com', 'https://editora.globo.com'),
('Companhia das Letras', 'São Paulo, SP', '(11) 2345-6789', 'contato@companhiadasletras.com.br', 'https://companhiadasletras.com.br'),
('Editora Record', 'Rio de Janeiro, RJ', '(21) 3456-7890', 'contato@record.com.br', 'https://record.com.br'),
('Editora Intrínseca', 'Rio de Janeiro, RJ', '(21) 4567-8901', 'contato@intrinseca.com.br', 'https://intrinseca.com.br'),
('Editora Rocco', 'Rio de Janeiro, RJ', '(21) 5678-9012', 'contato@rocco.com.br', 'https://rocco.com.br');

-- Inserir autores de exemplo
INSERT INTO autores (nome, biografia, data_nascimento, nacionalidade) VALUES
('Machado de Assis', 'Joaquim Maria Machado de Assis foi um escritor brasileiro, amplamente considerado como o maior nome da literatura brasileira.', '1839-06-21', 'Brasileira'),
('Clarice Lispector', 'Clarice Lispector foi uma escritora e jornalista brasileira nascida na Ucrânia, autora de romances, contos e ensaios.', '1920-12-10', 'Brasileira'),
('Paulo Coelho', 'Paulo Coelho é um escritor e letrista brasileiro. É o escritor brasileiro mais vendido de todos os tempos.', '1947-08-24', 'Brasileira'),
('José Saramago', 'José de Sousa Saramago foi um escritor português, ganhador do Prêmio Nobel de Literatura de 1998.', '1922-11-16', 'Portuguesa'),
('Isabel Allende', 'Isabel Allende é uma escritora chilena naturalizada americana, autora de mais de 20 livros.', '1942-08-02', 'Chilena');

-- Inserir tags de exemplo
INSERT INTO tags (nome, cor) VALUES
('Clássico', '#8b4513'),
('Bestseller', '#ff6b6b'),
('Prêmio', '#4ecdc4'),
('Nacional', '#45b7d1'),
('Internacional', '#f7ca18'),
('Adaptado', '#9b59b6'),
('Série', '#e67e22'),
('Standalone', '#27ae60');

-- Inserir usuário administrador de exemplo
INSERT INTO usuarios (nome, email, senha_hash) VALUES
('Administrador', 'admin@sistema.com', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi'); -- senha: password

-- Obter IDs das categorias e editoras para usar nos livros
-- (Nota: Em um ambiente real, você substituiria pelos UUIDs reais gerados)