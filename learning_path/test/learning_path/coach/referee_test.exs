defmodule LearningPath.Coach.RefereeTest do
  use ExUnit.Case, async: true

  alias LearningPath.Coach.Referee
  alias LearningPath.Skills.{Graph, Skill}

  @javascript %Skill{id: 1, name: "JavaScript", parent_id: nil}
  @typescript %Skill{id: 2, name: "TypeScript", parent_id: 1}
  @angular %Skill{id: 3, name: "Angular", parent_id: 2}
  @docker %Skill{id: 4, name: "Docker", parent_id: nil}

  @graph Graph.new([@javascript, @typescript, @angular, @docker])
  @todo [@typescript, @angular, @docker]

  describe "respond/3" do
    test "agrees with a move the graph allows" do
      reply = Referee.respond("I want Docker before TypeScript", @todo, @graph)

      assert reply.verdict == :agree
      assert reply.proposal == [4, 2, 3]
    end

    test "offers a compromise when the skill depends on an unfinished one" do
      reply = Referee.respond("Angular first please", [@typescript, @docker, @angular], @graph)

      assert reply.verdict == :compromise
      assert reply.proposal == [2, 3, 4]
      assert reply.content =~ "Angular builds on TypeScript"
    end

    test "refuses a move that only a prerequisite stands in the way of" do
      reply = Referee.respond("Can Angular go before TypeScript?", @todo, @graph)

      assert reply.verdict == :disagree
      assert reply.proposal == nil
      assert reply.content =~ "builds on TypeScript"
    end

    test "explains a step's position when no move is asked for" do
      reply = Referee.respond("Why is TypeScript here?", @todo, @graph)

      assert reply.verdict == :explain
      assert reply.content =~ "Angular builds on it"
    end

    test "asks for a concrete request when it understands nothing" do
      assert %{verdict: :explain, proposal: nil} = Referee.respond("hmm", @todo, @graph)
    end

    test "a move keyword applies to the first skill mentioned" do
      reply = Referee.respond("Docker first, TypeScript can wait", @todo, @graph)
      assert reply.proposal == [4, 2, 3]
    end

    test "postponing stops just before the skills that depend on it" do
      reply = Referee.respond("push TypeScript later", [@typescript, @docker, @angular], @graph)

      assert reply.verdict == :compromise
      assert reply.proposal == [4, 2, 3]
      assert reply.content =~ "Angular builds on TypeScript"
    end
  end

  describe "settle/3" do
    test "detects unchanged, valid and adjusted orders" do
      assert Referee.settle([2, 3, 4], [2, 3, 4], @graph) == {:unchanged, [2, 3, 4]}
      assert Referee.settle([4, 2, 3], [2, 3, 4], @graph) == {:as_requested, [4, 2, 3]}
      assert Referee.settle([3, 4, 2], [2, 3, 4], @graph) == {:unchanged, [2, 3, 4]}
      assert Referee.settle([4, 3], [2, 3, 4], @graph) == {:adjusted, [4, 2, 3]}
    end

    test "ignores skills that are not unfinished steps" do
      assert Referee.settle([99, 4], [2, 3, 4], @graph) == {:as_requested, [4, 2, 3]}
    end
  end
end
