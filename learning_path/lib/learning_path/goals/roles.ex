defmodule LearningPath.Goals.Roles do
  @moduledoc """
  Curated role goals. Each role lists the skills it needs, by name as they
  appear in the skill graph, with the target level for each.
  """

  @roles [
    %{
      key: "backend-node",
      title: "Backend Node.js developer",
      skills: [
        {"Node.js", 4},
        {"TypeScript", 3},
        {"Express.js", 3},
        {"REST API", 3},
        {"PostgreSQL", 3},
        {"Redis", 2},
        {"Docker", 2},
        {"Jest", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "frontend-react",
      title: "Frontend React developer",
      skills: [
        {"HTML", 3},
        {"CSS", 3},
        {"TypeScript", 3},
        {"React.js", 4},
        {"Next.js", 3},
        {"Tailwind", 2},
        {"Vite", 2},
        {"Jest", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "java-backend",
      title: "Java backend developer",
      skills: [
        {"Java", 4},
        {"Spring Boot", 4},
        {"REST API", 3},
        {"PostgreSQL", 3},
        {"Microservices", 3},
        {"RabbitMQ", 2},
        {"Docker", 3},
        {"Git", 3}
      ]
    },
    %{
      key: "devops",
      title: "DevOps engineer",
      skills: [
        {"Linux", 3},
        {"Bash", 3},
        {"Docker", 4},
        {"Kubernetes", 3},
        {"Terraform", 3},
        {"AWS", 3},
        {"GitHub Actions", 3},
        {"Grafana", 2}
      ]
    },
    %{
      key: "data-engineer",
      title: "Python data engineer",
      skills: [
        {"Python", 4},
        {"Pandas", 3},
        {"NumPy", 2},
        {"PostgreSQL", 3},
        {"Data Engineering", 3},
        {"AWS S3", 2},
        {"Docker", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "ai-engineer",
      title: "AI engineer",
      skills: [
        {"Python", 4},
        {"FastAPI", 3},
        {"Prompt Engineering", 3},
        {"OpenAI API", 3},
        {"LangChain", 3},
        {"RAG", 3},
        {"AI Engineering", 3},
        {"Docker", 2}
      ]
    },
    %{
      key: "mobile-flutter",
      title: "Flutter mobile developer",
      skills: [
        {"Dart", 3},
        {"Flutter", 4},
        {"Mobile", 3},
        {"Firebase", 3},
        {"REST API", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "qa-automation",
      title: "QA automation engineer",
      skills: [
        {"QA", 3},
        {"Automation Testing", 4},
        {"Playwright", 3},
        {"Cypress", 3},
        {"Postman", 3},
        {"Selenium", 2},
        {"GitHub Actions", 2}
      ]
    }
  ]

  def all, do: @roles

  def keys, do: Enum.map(@roles, & &1.key)

  def fetch(key), do: Enum.find(@roles, &(&1.key == key))

  def options, do: Enum.map(@roles, &{&1.title, &1.key})
end
