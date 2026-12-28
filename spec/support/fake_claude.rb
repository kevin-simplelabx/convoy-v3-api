# A stand-in for the Claude client: records each request and replies with the JSON a test sets.
# V8-E2: Ai::Extract streams, so `beta.messages.stream` replays the reply as stream events (message_start, the JSON in
# `chunks` text deltas, message_delta). `pause` sleeps between events; `hold_after: n` stops sending after n text deltas
# until the stream is closed (a slow answer, to test Stop and the time limit); `closed` tells the stream was closed.
class FakeClaude
  Block = Struct.new(:type, :text)
  Usage = Struct.new(:input_tokens, :output_tokens)
  Reply = Struct.new(:content, :stop_reason, :model, :usage)
  Count = Struct.new(:input_tokens)
  Event = Struct.new(:type, :message, :delta, :usage, keyword_init: true)
  Delta = Struct.new(:type, :text, :stop_reason, keyword_init: true)
  StartMessage = Struct.new(:model, :usage)

  class Stream
    def initialize(events, pause:, hold_after:, fake:)
      @events = events
      @pause = pause
      @hold_after = hold_after
      @fake = fake
    end

    def each
      sent = 0
      @events.each do |e|
        if @hold_after && e.type == :content_block_delta && sent >= @hold_after
          waited = 0
          until @fake.closed || @fake.released || waited > 500 # never longer than 5 s
            sleep 0.01
            waited += 1
          end
        end
        sleep @pause if @pause.positive?
        yield e
        sent += 1 if e.type == :content_block_delta
      end
    end

    def close
      @fake.closed = true
    end
  end

  attr_reader :requests
  attr_accessor :reply, :stop_reason, :error, :input_tokens, :chunks, :pause, :hold_after, :closed, :released

  def initialize
    @requests = []
    @reply = {}
    @stop_reason = :end_turn
    @input_tokens = 1200
    @chunks = 3
    @pause = 0
  end

  def count_tokens(**) = Count.new(input_tokens)

  # One reply per call: an Array of replies is answered in order (a read that makes two calls, e.g. trip_fill).
  def next_reply = reply.is_a?(Array) ? reply.shift : reply

  def beta = self
  def messages = self

  def create(**params)
    @requests << params
    raise error if error

    Reply.new([ Block.new(:text, next_reply.to_json) ], stop_reason, Ai::MODEL.to_sym, Usage.new(1200, 80))
  end

  def stream(**params)
    @requests << params
    raise error if error

    json = next_reply.to_json
    size = (json.size / chunks.to_f).ceil
    deltas = json.chars.each_slice([ size, 1 ].max).map { |c| Event.new(type: :content_block_delta, delta: Delta.new(type: :text_delta, text: c.join)) }
    events = [ Event.new(type: :message_start, message: StartMessage.new(Ai::MODEL.to_sym, Usage.new(1200, 0))), *deltas,
               Event.new(type: :message_delta, delta: Delta.new(stop_reason:), usage: Usage.new(1200, 80)) ]
    Stream.new(events, pause: pause, hold_after:, fake: self)
  end
end

module FakeClaudeHelper
  def fake_claude = @fake_claude ||= FakeClaude.new
end

RSpec.configure do |config|
  config.include FakeClaudeHelper
  config.before { Ai.client = fake_claude }
  config.after do
    fake_claude.released = true
    Ai.client = nil
  end
end
