# frozen_string_literal: true

class PartnerOffersController < ApplicationController
  allow_unauthenticated_access only: :index

  def index
    @deals = view_context.affiliate_catalog_for(terms: ShopTheLook.catalog_terms, limit: 12)
    return head :not_found if @deals.empty?

    @vouchers = view_context.affiliate_catalog_vouchers
  end
end
