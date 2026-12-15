\set ON_ERROR_STOP on
\set ECHO none
\set QUIET 1
\getenv app_password QUIZ_APP_DB_PASSWORD
\getenv migration_password QUIZ_MIGRATION_DB_PASSWORD
SELECT format('CREATE ROLE quiz_migrator LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD %L', :'migration_password')
WHERE NOT EXISTS(SELECT FROM pg_roles WHERE rolname='quiz_migrator')\gexec
SELECT format('CREATE ROLE quiz_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD %L', :'app_password')
WHERE NOT EXISTS(SELECT FROM pg_roles WHERE rolname='quiz_app')\gexec
SELECT 'CREATE DATABASE plugin_quiz OWNER quiz_migrator'
WHERE NOT EXISTS(SELECT FROM pg_database WHERE datname='plugin_quiz')\gexec
\connect plugin_quiz
REVOKE ALL ON DATABASE plugin_quiz FROM PUBLIC;
GRANT CONNECT ON DATABASE plugin_quiz TO quiz_app;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
ALTER SCHEMA public OWNER TO quiz_migrator;
GRANT USAGE ON SCHEMA public TO quiz_app;
GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA public TO quiz_app;
ALTER DEFAULT PRIVILEGES FOR ROLE quiz_migrator IN SCHEMA public GRANT SELECT,INSERT,UPDATE,DELETE ON TABLES TO quiz_app;
