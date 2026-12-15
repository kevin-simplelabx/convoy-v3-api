# One Claude call that reads a file and/or text and replies with JSON matching a schema (structured outputs).
# Server-side fallback is on: a refused request is retried on a model the API picks.
module Ai
  class Extract < ApplicationService
    FALLBACK_BETA = "server-side-fallback-2026-07-01"
    # The most one read may send (about 30-60 PDF pages), counted with the free count_tokens call before the paid one,
    # so a huge file cannot spend much credit. ENV AI_MAX_INPUT_TOKENS changes it.
    MAX_INPUT_TOKENS = ENV.fetch("AI_MAX_INPUT_TOKENS", 100_000).to_i

    Result = Data.define(:data, :model, :input_tokens, :output_tokens)

    def initialize(instructions:, schema:, attachment: nil, text: nil, effort: :medium, max_tokens: 16_000)
      @instructions = instructions
      @schema = schema
      @attachment = attachment
      @text = text
      @effort = effort
      @max_tokens = max_tokens
    end

    def call
      messages = [ { role: :user, content: } ]
      check_size!(messages)
      message = Ai.client.beta.messages.create(
        model: Ai::MODEL,
        max_tokens: @max_tokens,
        messages:,
        output_config: { effort: @effort, format: { type: :json_schema, schema: @schema } },
        betas: [ FALLBACK_BETA ],
        fallbacks: :default
      )
      raise Error, "Claude declined to read this" if message.stop_reason == :refusal
      raise Error, "The reply was cut off. Try a shorter file" if message.stop_reason == :max_tokens

      reply = message.content.select { |b| b.type == :text }.map(&:text).join
      Result.new(JSON.parse(reply), message.model.to_s, message.usage.input_tokens, message.usage.output_tokens)
    rescue JSON::ParserError
      raise Error, "The reply could not be read"
    rescue Anthropic::Errors::RateLimitError, Anthropic::Errors::InternalServerError, Anthropic::Errors::APIConnectionError
      raise Error, "Claude is busy right now. Try again in a minute"
    rescue Anthropic::Errors::AuthenticationError, Anthropic::Errors::PermissionDeniedError
      raise Error, "Reading with Claude is not set up (API key missing or not allowed)"
    rescue Anthropic::Errors::APIStatusError => e
      raise Error, "Claude could not read this (#{e.message.truncate(120)})"
    end

    private

    def check_size!(messages)
      tokens = Ai.client.messages.count_tokens(model: Ai::MODEL, messages:).input_tokens
      raise Error, "This file is too long to read in one go. Send only the pages you need" if tokens > MAX_INPUT_TOKENS
    end

    def content
      blocks = []
      blocks << Attachment.block(@attachment) if @attachment.present?
      blocks << { type: :text, text: [ @instructions, @text.presence ].compact.join("\n\n") }
      blocks
    end
  end
end
