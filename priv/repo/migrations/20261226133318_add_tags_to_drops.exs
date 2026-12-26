defmodule ElixirDrops.Repo.Migrations.AddTagsToDrops do
  use Ecto.Migration

  # Updating a row fires the trigger, which recomputes its search vector.
  @backfill_search_vectors "UPDATE drops SET search_vector = NULL"

  @spec up() :: term()
  def up do
    alter table(:drops) do
      add :tags, {:array, :string}, null: false, default: []
    end

    create index(:drops, [:tags], using: :gin)

    execute """
    CREATE OR REPLACE FUNCTION update_drops_search_vector()
    RETURNS trigger AS $$
    BEGIN
      NEW.search_vector :=
        setweight(to_tsvector('english', COALESCE(NEW.title, '')), 'A') ||
        setweight(to_tsvector('english', COALESCE(NEW.body, '')), 'B') ||
        setweight(to_tsvector('english', array_to_string(coalesce(new.tags, '{}'), ' ')), 'B');
      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """

    execute @backfill_search_vectors
  end

  @spec down() :: term()
  def down do
    execute """
    CREATE OR REPLACE FUNCTION update_drops_search_vector()
    RETURNS trigger AS $$
    BEGIN
      NEW.search_vector :=
        setweight(to_tsvector('english', COALESCE(NEW.title, '')), 'A') ||
        setweight(to_tsvector('english', COALESCE(NEW.body, '')), 'B');
      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """

    drop index(:drops, [:tags], using: :gin)

    alter table(:drops) do
      remove :tags
    end

    execute @backfill_search_vectors
  end
end
