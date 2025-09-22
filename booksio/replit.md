# Overview

This is a Book Registration and Management System built in PHP with PostgreSQL. The system provides comprehensive functionality for managing a personal or organizational book library, including user authentication, detailed book information management, author and publisher relationships, categorization with tags, user ratings, reading progress tracking, and favorites management. The system is designed with a focus on data integrity, performance optimization, and audit trails.

# User Preferences

Preferred communication style: Simple, everyday language.

# System Architecture

## Backend Architecture
- **Language**: PHP-based web application
- **Database**: PostgreSQL 12+ with UUID primary keys for scalability
- **Authentication**: Session-based user authentication system with secure password hashing
- **Data Design Patterns**:
  - UUID primary keys instead of auto-incrementing integers for better scalability
  - Soft delete pattern using `ativo` (active) boolean fields
  - Audit trail implementation with `created_at` and `updated_at` timestamps
  - Referential integrity constraints across all relationships

## Database Design
- **Primary Storage**: PostgreSQL with UTF-8 encoding and Brazilian Portuguese locale
- **Extensions**: Uses `uuid-ossp` extension for UUID generation
- **Performance Optimization**: Strategic indexing for high-performance queries
- **Data Validation**: Database-level constraints for data integrity
- **Advanced Features**: 
  - Database views for complex queries
  - Automatic triggers for audit purposes
  - Relationship management for books, authors, publishers, categories, and tags

## Core Data Models
- **Users**: Complete user management with authentication and session tracking
- **Books**: Detailed book information with flexible author and publisher relationships
- **Authors & Publishers**: Separate entities with many-to-many relationships to books
- **Categories & Tags**: Dual organization system for flexible book classification
- **Ratings**: 1-5 star rating system tied to users and books
- **Reading Progress**: Track reading status and progress for each user
- **Favorites**: User-specific book favoriting system

## Security Architecture
- Password hashing for user credentials
- Session-based authentication system
- Database-level constraints for data validation
- Soft delete patterns to preserve data integrity

# External Dependencies

## Database Systems
- **PostgreSQL 12+**: Primary database system with UUID extension support
- **uuid-ossp extension**: For generating UUID primary keys

## Potential PHP Dependencies
- PHP database abstraction layer (likely PDO or similar)
- Password hashing functions (PHP's built-in password_hash/password_verify)
- Session management capabilities

## Development Tools
- Database migration and schema management tools (implied by the structured documentation)
- Potentially SQL query builders or ORM systems for PHP

Note: The codebase appears to be primarily focused on database design and structure, with the application layer implementation details not fully visible in the provided documentation.