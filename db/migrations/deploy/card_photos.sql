-- Deploy app:card_photos to pg

BEGIN;

    SET LOCAL search_path = api, public;
    \ir ../../src/api/recipes.sql;

COMMIT;
