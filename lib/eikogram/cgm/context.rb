# frozen_string_literal: true

module Eikogram
  module Cgm
    # CONTEXT: the state that belongs to one Ractor and is never shared.
    #
    # The gem keeps two kinds of module-level state:
    #
    # - GLOBAL READ-ONLY content (the element catalogue and inventory, the
    #   enumerated vocabularies, the clear-text name tables, the profile
    #   tables) is built once, deep-frozen with Ractor.make_shareable and
    #   shared with every Ractor through Eikogram::Cgm.read_only.
    # - CONTEXT content lives here: the table a worker Ractor builds for
    #   itself when it reaches a read-only table before the main Ractor has
    #   published it.
    #
    # Reach it through +Eikogram::Cgm.context+. A class-level ivar holding any
    # of this would raise Ractor::IsolationError in a worker Ractor.
    class Context
      def initialize
        @guard = Mutex.new
        @memos = {}
      end

      # The value +name+ of this Ractor: the block runs once per Ractor, under
      # the context's guard. A build must not reach its own memo again: the
      # guard is not reentrant.
      def memo(name)
        @guard.synchronize do
          @memos.key?(name) ? @memos[name] : (@memos[name] = yield)
        end
      end
    end
  end
end
