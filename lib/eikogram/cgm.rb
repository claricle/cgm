# frozen_string_literal: true

module Eikogram
  module Cgm
    autoload :VERSION, "eikogram/cgm/version"

    # Per-Ractor state (see Context: Ractor safety)
    autoload :Context, "eikogram/cgm/context"

    # Errors
    autoload :Error, "eikogram/cgm/errors"
    autoload :TruncatedElement, "eikogram/cgm/errors"
    autoload :BadLength, "eikogram/cgm/errors"
    autoload :MissingEnd, "eikogram/cgm/errors"
    autoload :ClearTextError, "eikogram/cgm/errors"

    # General-purpose value types
    autoload :Precision, "eikogram/cgm/precision"

    # The binary encoding reader of ISO/IEC 8632-3
    autoload :Binary, "eikogram/cgm/binary"

    # The clear-text encoding reader and writer of ISO/IEC 8632-4
    autoload :ClearText, "eikogram/cgm/cleartext"

    # Profile validation
    autoload :WebCGM, "eikogram/cgm/webcgm"

    # The typed metafile model
    autoload :Catalogue, "eikogram/cgm/catalogue"
    autoload :Document, "eikogram/cgm/document"
    autoload :Element, "eikogram/cgm/element"
    autoload :Parameters, "eikogram/cgm/parameters"
    autoload :State, "eikogram/cgm/state"

    # The Ractor that loaded the gem: the only one allowed to publish global
    # read-only content (see .read_only).
    MAIN_RACTOR = Ractor.current

    # The context of the main Ractor, built while the gem loads. It is one
    # object for every thread of the main Ractor on every Ruby version — before
    # 3.4 the per-Ractor fallback storage is per thread, which would rebuild
    # the context's memos per thread. A worker Ractor never reads it.
    MAIN_CONTEXT = Context.new

    # The key a worker Ractor's context is stored under.
    CONTEXT_KEY = :eikogram_cgm_context
    private_constant :MAIN_RACTOR, :MAIN_CONTEXT, :CONTEXT_KEY

    class << self
      # The context of the current Ractor (Eikogram::Cgm::Context): the state
      # that belongs to one Ractor and is never shared.
      #
      # A worker Ractor keeps its context in Ractor-local storage —
      # Ractor.current[] on Ruby 3.4+, Thread.current[] before it — because a
      # class-level instance variable raises Ractor::IsolationError there.
      def context
        return MAIN_CONTEXT if MAIN_RACTOR.equal?(Ractor.current)

        ractor = Ractor.current
        store = ractor.respond_to?(:[]) ? ractor : Thread.current
        store[CONTEXT_KEY] ||= Context.new
      end

      # Whether this is the Ractor that loaded the gem.
      def main_ractor?
        MAIN_RACTOR.equal?(Ractor.current)
      end

      # GLOBAL READ-ONLY content: the block runs once per Ractor, its value is
      # deep-frozen with Ractor.make_shareable and — from the main Ractor —
      # published as the constant +name+ of +owner+, so every Ractor reads the
      # same shareable object. A worker Ractor that reaches the build first
      # keeps its own shareable copy in its context (CONTEXT), because only the
      # main Ractor may define the constant.
      def read_only(owner, name)
        return owner.const_get(name, false) if owner.const_defined?(name, false)

        context.memo([owner, name]) do
          built = Ractor.make_shareable(yield)
          owner.const_set(name, built) if main_ractor?

          built
        end
      end

      # One-shot: binary metafile octets -> +Document+.
      #
      # Parsing never raises for a fault in the metafile; the errors are on
      # the document instead.
      #
      # Example:
      #   document = Eikogram::Cgm.parse(File.binread("drawing.cgm"))
      #   document.valid?          # => true
      #   document.pictures.size   # => 1
      def parse(octets)
        Binary::Parser.new(octets).parse
      end

      # One-shot: clear-text metafile octets (ISO/IEC 8632-4) -> +Document+.
      #
      # Clear text is text, not a binary stream, so a malformed metafile
      # raises {ClearTextError} with the byte offset of the fault instead of
      # returning an error-carrying document.
      #
      # Example:
      #   document = Eikogram::Cgm.parse_cleartext("BEGMF 'p'; ENDMF;")
      #   document.encoding        # => :clear_text
      def parse_cleartext(octets)
        ClearText.parse(octets)
      end
    end
  end
end
