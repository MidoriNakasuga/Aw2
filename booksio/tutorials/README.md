# 📚 Tutoriais - Sistema de Gerenciamento de Livros

Este diretório contém tutoriais completos para usar todas as funcionalidades do Sistema de Gerenciamento de Livros. Cada tutorial é independente e focado em uma funcionalidade específica.

## 📋 Índice de Tutoriais

### 👤 **Gestão de Usuários**
- [1. Cadastro e Login de Usuários](01-cadastro-login-usuarios.md)
- [2. Gerenciamento de Sessões](02-gerenciamento-sessoes.md)

### 📚 **Gestão de Livros**
- [3. Cadastro de Livros](03-cadastro-livros.md)
- [4. Gerenciamento de Autores](04-gerenciamento-autores.md)
- [5. Gerenciamento de Categorias e Tags](05-gerenciamento-categorias.md)

### ⭐ **Interação com Livros**
- [6. Sistema de Avaliações](06-sistema-avaliacoes.md)
- [7. Controle de Leituras e Progresso](07-controle-leituras.md)
- [8. Sistema de Favoritos](08-sistema-favoritos.md)

### 🔍 **Busca e Descoberta**
- [9. Busca e Filtragem Avançada](09-busca-filtragem.md)
- [10. Sistema de Recomendações](10-sistema-recomendacoes.md)

### 📊 **Relatórios e Estatísticas**
- [11. Dashboard de Estatísticas](11-dashboard-estatisticas.md)
- [12. Relatórios Mensais](12-relatorios-mensais.md)

### 🔧 **Funcionalidades Administrativas**
- [13. Funções Administrativas](13-funcoes-administrativas.md)
- [14. Manutenção do Sistema](14-manutencao-sistema.md)

## 🚀 Como Usar os Tutoriais

1. **Pré-requisitos**: Certifique-se de que o banco de dados está configurado seguindo o [README principal](../database/README.md)

2. **Ordem de Leitura**: 
   - Usuários iniciantes: siga a ordem numérica
   - Desenvolvedores: acesse diretamente o tutorial da funcionalidade desejada

3. **Exemplos Práticos**: Cada tutorial contém:
   - Códigos SQL prontos para usar
   - Exemplos de código PHP
   - Casos de uso reais
   - Tratamento de erros

4. **Testes**: Execute os exemplos em um ambiente de teste antes de aplicar em produção

## ⚡ Acesso Rápido por Funcionalidade

| Funcionalidade | Tutorial | Tabelas Principais |
|---|---|---|
| **Autenticação** | [Tutorial 1](01-cadastro-login-usuarios.md) | `usuarios`, `sessoes_usuario` |
| **Cadastrar Livros** | [Tutorial 3](03-cadastro-livros.md) | `livros`, `livros_autores` |
| **Avaliar Livros** | [Tutorial 6](06-sistema-avaliacoes.md) | `avaliacoes` |
| **Acompanhar Leituras** | [Tutorial 7](07-controle-leituras.md) | `leituras` |
| **Buscar Livros** | [Tutorial 9](09-busca-filtragem.md) | `view_livros_completos` |
| **Ver Estatísticas** | [Tutorial 11](11-dashboard-estatisticas.md) | `view_usuarios_estatisticas` |

## 🎯 Funcionalidades por Tipo de Usuário

### **Usuário Final:**
- Cadastro e login
- Buscar e filtrar livros
- Avaliar livros
- Controlar progresso de leitura
- Gerenciar lista de favoritos
- Ver estatísticas pessoais

### **Administrador:**
- Todas as funcionalidades do usuário final
- Cadastrar novos livros
- Gerenciar autores e editoras
- Criar categorias e tags
- Acessar relatórios do sistema
- Funções de manutenção

## 📞 Suporte

Para dúvidas sobre os tutoriais:
1. Consulte a documentação técnica em `database/README.md`
2. Verifique os exemplos de código em cada tutorial
3. Execute os scripts de teste fornecidos

---

**💡 Dica**: Marque este arquivo nos favoritos do seu navegador para acesso rápido aos tutoriais!