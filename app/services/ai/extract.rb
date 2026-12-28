# One Claude call that reads a file and/or text and replies with JSON matching a schema (structured outputs).
# Server-side fallback is on: a refused request is retried on a model the API picks.
#
# V8-E2: the answer is streamed. The stream is read on its own thread; this thread wakes about once a second (TICK) and
# hands the text so far to `watch` (DocumentRead::Watch: writes `progress`, sees Stop and the 150 s limit). When the watch
# says stop, the stream is closed at once (the HTTP connection ends, so Claude writes and bills no more tokens) and
# Stopped is raised; nothing after that is used.
module Ai
  class Extract < ApplicationService
    FALLBACK_BETA = "server-side-fallback-2026-07-01"
    # The most one read may send (about 30-60 PDF pages), counted with the free count_tokens call before the paid one,
    # so a huge file cannot spend much credit. ENV AI_MAX_INPUT_TOKENS changes it.
    MAX_INPUT_TOKENS = ENV.fetch("AI_MAX_INPUT_TOKENS", 100_000).to_i
    TICK = 1.0

    Result = Data.define(:data, :model, :input_tokens, :output_tokens)

    # Raised when the watch stops the read: reason :cancelled (Stop) or :timeout (the server limit).
    class Stopped < StandardError
      attr_reader :reason

      def initialize(reason)
        @reason = reason
        super("Reading stopped (#{reason})")
      end
    end

    # watch: responds to #tick(text_so_far) → nil to go on, or :cancelled / :timeout to stop.
    def initialize(instructions:, schema:, attachment: nil, text: nil, effort: :medium, max_tokens: 16_000, watch: nil)
      @instructions = instructions
      @schema = schema
      @attachment = attachment
      @text = text
      @effort = effort
      @max_tokens = max_tokens
      @watch = watch
    end

    def call
      messages = [ { role: :user, content: } ]
      check_size!(messages)
      answer = stream(
        model: Ai::MODEL,
        max_tokens: @max_tokens,
        messages:,
        output_config: { effort: @effort, format: { type: :json_schema, schema: @schema } },
        betas: [ FALLBACK_BETA ],
        fallbacks: :default
      )
      raise Error, "Claude declined to read this" if answer[:stop_reason] == :refusal
      raise Error, "The reply was cut off. Try a shorter file" if answer[:stop_reason] == :max_tokens

      Result.new(JSON.parse(answer[:text]), answer[:model].to_s, answer[:input_tokens], answer[:output_tokens])
    rescue JSON::ParserError
      raise Error, "The reply could not be read"
    rescue Anthropic::Errors::RateLimitError, Anthropic::Errors::InternalServerError, Anthropic::Errors::APIConnectionError
      raise Error, "Claude is busy right now. Try again in a minute"
    rescue Anthropic::Errors::AuthenticationError, Anthropic::Errors::PermissionDeniedError
      raise Error, "Reading with Claude is not set up (API key missing or not allowed)"
    rescue Anthropic::Errors::APIStatusError => e
      # The full reason (the API's own message) goes to the log; the user sees a short one.
      Rails.logger.error("[ai] Claude read failed: #{e.class}: #{e.message}")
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

    # Reads the stream on a worker thread and ticks the watch from this one, so Stop is seen within a second even while
    # Claude is thinking and sends no text. A stopped worker is killed: its ensure closes the stream.
    def stream(params)
      answer = { text: +"", model: nil, stop_reason: nil, input_tokens: nil, output_tokens: nil }
      lock = Mutex.new
      worker = Thread.new do
        Thread.current.report_on_exception = false
        stream = nil
        begin
          stream = Ai.client.beta.messages.stream(**params)
          stream.each { |event| lock.synchronize { take(event, answer) } }
        ensure
          stream&.close
        end
      end

      until worker.join(TICK)
        next unless @watch

        reason = @watch.tick(lock.synchronize { answer[:text].dup })
        next unless reason

        worker.kill
        worker.join(5)
        raise Stopped, reason
      end
      worker.value
      answer
    end

    # Keeps what the answer needs from one stream event (raw events; the helper's own events are skipped).
    def take(event, answer)
      case event.type
      when :message_start
        answer[:model] = event.message.model
        answer[:input_tokens] = event.message.usage&.input_tokens
      when :content_block_delta
        answer[:text] << event.delta.text if event.delta.type == :text_delta
      when :message_delta
        answer[:stop_reason] = event.delta.stop_reason
        answer[:output_tokens] = event.usage&.output_tokens
      end
    end
  end
end
