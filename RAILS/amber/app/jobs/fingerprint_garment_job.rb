# frozen_string_literal: true

# Stores a local CRC fingerprint for change-detection — not a semantic embedding.
# Real fashion embeddings (OpenRouter / pgvector) remain planned.
class FingerprintGarmentJob < ApplicationJob
  queue_as :default

  # A second fingerprint for an item already waiting would write the same row.
  limits_concurrency to: 1, key: ->(item_id) { item_id }, duration: 2.hours, on_conflict: :discard

  def perform(item_id)
    # Both associations preloaded: strict_loading_by_default raises on the bare
    # item.user and garment_embedding reads.
    item = Item.includes(:user, :garment_embedding).find(item_id)
    vector = WardrobeAi.new(item.user).fingerprint_for(item)
    return if vector.blank?

    attributes = fingerprint_attributes(item, vector)
    embedding = item.garment_embedding
    embedding ? embedding.update!(attributes) : item.create_garment_embedding!(attributes)
  end

  private

  # GarmentEmbedding requires provider and model, so the row is written once
  # with every attribute rather than created empty and updated afterwards.
  def fingerprint_attributes(item, vector)
    {
      provider: "local",
      model: "crc32-fingerprint-64",
      dimensions: vector.length,
      vector: vector,
      metadata: {
        kind: "fingerprint_not_embedding",
        text: item.embedding_text,
        fingerprinted_at: Time.current.iso8601,
      },
    }
  end
end
