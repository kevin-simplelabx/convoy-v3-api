# Lists: ransack filter (params[:q]) + pagy page, rendered as { data: [...], meta: { page, limit, count, pages } }.
module Paginated
  extend ActiveSupport::Concern
  include Pagy::Backend

  private

  # A block renders the page's rows itself, for lists without a blueprint.
  def render_page(scope, blueprint = nil, meta: {}, **options)
    pagy, records = pagy(scope, **default_limit)
    render json: {
      data: block_given? ? yield(records.to_a) : blueprint.render_as_hash(present(records), **options),
      meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages }.merge(meta)
    }
  end

  # A list with its own page size (riders of a school: 100) overrides this; ?limit= still wins.
  def page_size = nil

  def default_limit = page_size ? { limit: params[:limit].presence&.to_i&.clamp(1, Pagy::DEFAULT[:limit_max]) || page_size } : {}

  # Small lists (types, teams, a client's sites): every row, no paging.
  def render_list(scope, blueprint, meta: {}, **options)
    render json: { data: blueprint.render_as_hash(present(scope), **options), meta: }
  end

  # Only q[field_pred]=value hashes filter; a bare ?q=text (String) is ignored.
  def ransack_params
    q = params[:q]
    q.is_a?(ActionController::Parameters) ? q.permit!.to_h : {}
  end
end
