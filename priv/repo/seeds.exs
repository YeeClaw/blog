# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Safe to run more than once: posts whose title already exists are skipped.
#
# The sample posts are shaped to exercise upcoming features:
#
#   * Markdown bodies with headings, lists, and code blocks (BLOG-2, BLOG-15)
#   * every GFM extension Blog.Markdown enables: tables, strikethrough,
#     autolinks, task lists, footnotes (BLOG-2)
#   * raw HTML and special characters that must be stripped or escaped (BLOG-2)
#   * one long post with many headings and code blocks (BLOG-15, BLOG-18)
#   * published_at spread across years and months (BLOG-16)
#   * one draft with no published_at (BLOG-22)
#   * tags on most posts (one left untagged), and ascii art on some
#   * one scheduled post, and one post over the editor's page budget
#   * threaded discussions, deep enough to hit the nesting caps, from
#     anonymous readers and signed-in users, with reactions
#
# Re-running also brings tags and art up to date on posts that already exist.
# Discussions are only seeded on posts that have no comments yet.
#
# Bodies that contain `#{` or backslashes use ~S""" so Elixir doesn't
# interpolate or unescape them.

alias Blog.Repo
alias Blog.Posts
alias Blog.Posts.Post
alias Blog.Accounts
alias Blog.Discussions

posts = [
  %{
    title: "Hello, World",
    published_at: ~U[2025-11-03 09:00:00Z],
    body: """
    Welcome to the blog. This is where I write about the things I build.

    ## Why another blog

    Mostly to learn Elixir and Phoenix by building something real.
    """
  },
  %{
    title: "Pattern Matching Is Not Assignment",
    published_at: ~U[2025-12-14 18:30:00Z],
    body: """
    In Elixir, `=` is the *match operator*, not assignment.

    ## Binding on the left

    ```elixir
    {:ok, post} = Blog.Posts.create_post(attrs)
    ```

    If the right side is `{:error, changeset}`, the match fails and raises.

    ## Matching in function heads

    Multiple clauses of the same function are tried top to bottom:

    ```elixir
    def mount(%{"id" => id}, _session, socket), do: ...
    def mount(_params, _session, socket), do: ...
    ```

    - The specific clause goes first.
    - The catch-all goes last.
    """
  },
  %{
    title: "Static Pages and the 14kb Rule",
    published_at: ~U[2026-02-08 12:00:00Z],
    body: """
    The first TCP round trip carries roughly 14kb. A page that fits in that
    budget renders without waiting on a second round trip.

    ## What this blog does about it

    1. Reader pages are dead views with no JavaScript.
    2. Everything interactive lives in its own LiveView.
    3. A test enforces the budget in CI.

    ## Where it gets hard

    ### Syntax highlighting

    Highlighted code adds a lot of markup.

    ### Tables of contents

    A long post's table of contents grows with the number of headings.
    """
  },
  %{
    title: "Processes All the Way Down",
    published_at: ~U[2026-02-21 20:15:00Z],
    body: """
    Every LiveView is a BEAM process with its own mailbox and state.

    ## Crashing is fine

    When a LiveView process crashes, the client reconnects and the process
    mounts again from scratch.

    ```elixir
    def handle_info({:new_comment, comment}, socket) do
      {:noreply, stream_insert(socket, :comments, comment)}
    end
    ```
    """
  },
  %{
    title: "Draft: Notes on Ecto Changesets",
    published_at: nil,
    body: """
    Unfinished. This post has no `published_at`, so it is a draft.

    ## Validations vs constraints

    - Validations run in memory.
    - Constraints run in the database.
    """
  },
  %{
    title: "A Field Guide to GitHub Flavored Markdown",
    published_at: ~U[2026-03-19 15:45:00Z],
    body: """
    Plain CommonMark has no tables or task lists. This blog turns on five GFM
    extensions, and this post uses every one of them.

    ## Tables

    | Extension       | Syntax            | Renders as        |
    |-----------------|-------------------|-------------------|
    | `table`         | pipes and dashes  | `<table>`         |
    | `strikethrough` | `~~text~~`        | `<del>`           |
    | `autolink`      | a bare URL        | `<a href>`        |
    | `tasklist`      | `- [x] item`      | a disabled box    |
    | `footnotes`     | `[^1]`            | `<sup>` + section |

    Columns can be aligned:

    | Left | Center | Right |
    |:-----|:------:|------:|
    | a    |   b    |     1 |
    | ccc  |  ddd   |   100 |

    ## Strikethrough

    The editor is ~~a LiveComponent~~ a full LiveView.

    ## Autolinks

    Phoenix lives at https://www.phoenixframework.org and MDEx at
    https://github.com/leandrocp/mdex. Neither URL is written as a link.

    ## Task lists

    - [x] Add `mdex` to the deps
    - [x] Write `Blog.Markdown`
    - [ ] Style the rendered HTML
    - [ ] Highlight code blocks

    ## Footnotes

    MDEx wraps a Rust parser[^comrak] and loads it as a NIF.[^nif]

    [^comrak]: The parser is comrak, which follows the CommonMark and GFM specs.
    [^nif]: A NIF is native code that the BEAM calls like an ordinary function.
    """
  },
  %{
    title: "What Happens to Raw HTML in a Post",
    published_at: ~U[2026-06-02 11:20:00Z],
    body: ~S"""
    Markdown allows raw HTML. This blog strips it, so every tag in this post
    should be missing from the rendered page.

    ## Inline tags

    This sentence has <b>bold</b> and <span style="color:red">red</span> tags.
    The words stay; the tags go.

    ## Block tags

    <script>alert("this must never run")</script>

    <div class="callout">
    A div with a class.
    </div>

    <details><summary>A collapsible section</summary>Hidden text.</details>

    ## A link with a dangerous scheme

    [Click me](javascript:alert(1)) should not produce a working
    `javascript:` link.

    ## Special characters

    These must be escaped, not parsed: 1 < 2, 3 > 2, and AT&T.

    In code they stay literal: `<div>`, `&amp;`, and `"#{interpolation}"`.

    ```html
    <p class="example">HTML inside a code block is shown, not rendered.</p>
    ```

    A backslash escape: \*not italic\*.
    """
  },
  %{
    title: "Supervision Trees, From the Ground Up",
    published_at: ~U[2026-09-27 08:05:00Z],
    body: ~S"""
    A long post with many sections and code blocks in several languages. It is
    the stress test for the table of contents and the 14kb budget.

    ## Processes

    Everything in Elixir runs inside a process. Processes are cheap: a fresh
    one costs a few kilobytes.

    ```elixir
    pid = spawn(fn -> IO.puts("hello from #{inspect(self())}") end)
    ```

    ### Mailboxes

    Each process has a mailbox. `send/2` puts a message in it, and `receive`
    takes one out.

    ```elixir
    send(pid, {:greet, "Ada"})

    receive do
      {:greet, name} -> IO.puts("Hi, #{name}")
    after
      1_000 -> IO.puts("nobody wrote")
    end
    ```

    ### Links and monitors

    A **link** ties two processes together: if one crashes, the other does too.
    A **monitor** only sends a `:DOWN` message.

    > Let it crash. A supervisor will restart it in a known good state.

    ## GenServers

    A GenServer wraps the receive loop for you.

    ```elixir
    defmodule Counter do
      use GenServer

      def start_link(start), do: GenServer.start_link(__MODULE__, start, name: __MODULE__)
      def increment, do: GenServer.call(__MODULE__, :increment)

      @impl true
      def init(start), do: {:ok, start}

      @impl true
      def handle_call(:increment, _from, n), do: {:reply, n + 1, n + 1}
    end
    ```

    ### Call vs cast

    1. `call` waits for a reply.
    2. `cast` returns immediately.
       - Use it when the caller doesn't need an answer.
       - Nothing tells you if the message was lost.
    3. `send` skips the GenServer API entirely.

    ## Supervisors

    A supervisor starts children and restarts them when they crash.

    ### Restart strategies

    | Strategy        | When one child crashes        |
    |-----------------|-------------------------------|
    | `:one_for_one`  | restart that child            |
    | `:one_for_all`  | restart every child           |
    | `:rest_for_one` | restart it and those after it |

    ### Child specs

    ```elixir
    children = [
      Blog.Repo,
      {Phoenix.PubSub, name: Blog.PubSub},
      BlogWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
    ```

    ## Watching it from the shell

    ```shell
    iex -S mix
    ```

    Then open the observer:

    ```shell
    :observer.start()
    ```

    ## The same idea in JavaScript

    JavaScript has no supervisors, so you write the restart loop by hand:

    ```javascript
    async function supervise(task) {
      for (;;) {
        try {
          await task();
        } catch (err) {
          console.error("restarting after", err);
        }
      }
    }
    ```

    ## Takeaways

    - Processes are cheap, so use many.
    - Crashes are local, so isolate risky work.
    - Supervisors turn crashes into restarts.
    """
  }
]

# A long run of hex barely compresses, so this post's page goes over the 14 KB
# first-round-trip budget: the editor's bar should turn red on it.
noise =
  1..260
  |> Enum.map_join("\n", fn i ->
    :crypto.hash(:sha256, "seed-#{i}") |> Base.encode16(case: :lower)
  end)

day = 24 * 60 * 60

posts =
  posts ++
    [
      %{
        title: "LiveView Streams Without the Mystery",
        published_at: ~U[2026-07-11 16:00:00Z],
        tag_list: "liveview, phoenix, elixir",
        body: """
        Streams keep a collection on the client and forget it on the server.

        ## Why not a list

        A list in assigns stays in the process's memory forever. A stream is
        sent once and then dropped.

        ```elixir
        socket |> stream(:posts, posts, reset: true)
        ```

        ## The catch

        - You can't count a stream.
        - You can't filter it in place: refetch and reset.
        """
      },
      %{
        title: "Ecto Queries Read Like SQL",
        published_at: ~U[2026-08-03 10:30:00Z],
        tag_list: "ecto, sqlite, elixir",
        art: "maze",
        body: """
        Ecto's query syntax is a thin layer over SQL, checked at compile time.

        ```elixir
        from p in Post,
          where: not is_nil(p.published_at),
          order_by: [desc: p.published_at],
          select: p.title
        ```

        | Ecto        | SQL        |
        |-------------|------------|
        | `where:`    | `WHERE`    |
        | `order_by:` | `ORDER BY` |
        | `select:`   | `SELECT`   |
        """
      },
      %{
        title: "Tags Are Just Strings (Until They Aren't)",
        published_at: ~U[2026-12-01 09:00:00Z],
        tag_list: "meta, ecto, Data Modeling",
        art: "file-tree",
        body: """
        Free-form tags drift: `Elixir`, `elixir` and `elixir-lang` end up as
        three tags. This blog normalizes them on save.

        1. Trim and downcase.
        2. Spaces and underscores become hyphens.
        3. Anything outside `a-z`, `0-9` and `-` is dropped.

        So the tag list on this post was typed as `Data Modeling`.
        """
      },
      %{
        title: "The Page Budget, Stress Tested",
        published_at: ~U[2026-12-04 21:00:00Z],
        tag_list: "performance, 14kb, meta",
        art: "tv-static",
        body: """
        This post is deliberately too big. Its HTML gzips past the 14 KB first
        round trip, so the editor's budget bar shows it in red.

        ## Incompressible noise

        ```text
        #{noise}
        ```
        """
      },
      %{
        title: "Deploying With Containers",
        # Scheduled: only an admin sees it until a week from the seed run.
        published_at: DateTime.utc_now() |> DateTime.add(7 * day) |> DateTime.truncate(:second),
        tag_list: "deploy, docker",
        art: "rocket",
        body: """
        Scheduled for next week. The image is built by Kaniko and pushed to the
        forge's registry.

        ```shell
        docker compose pull && docker compose up -d
        ```
        """
      }
    ]

# Tags and art for the original posts, by title. "What Happens to Raw HTML in
# a Post" stays untagged on purpose.
extras = %{
  "Hello, World" => %{tag_list: "meta", art: "coffee"},
  "Pattern Matching Is Not Assignment" => %{tag_list: "elixir, fundamentals"},
  "Static Pages and the 14kb Rule" => %{
    tag_list: "14kb, performance, phoenix",
    art: "progress-bar"
  },
  "Processes All the Way Down" => %{tag_list: "elixir, otp, liveview", art: "double-pendulum"},
  "Draft: Notes on Ecto Changesets" => %{tag_list: "ecto, elixir", art: "hourglass"},
  "A Field Guide to GitHub Flavored Markdown" => %{tag_list: "markdown, meta", art: "typewriter"},
  "Supervision Trees, From the Ground Up" => %{
    tag_list: "elixir, otp, fundamentals",
    art: "bonsai"
  }
}

seeded =
  for attrs <- posts do
    attrs = Map.merge(attrs, Map.get(extras, attrs.title, %{}))
    params = Map.take(attrs, [:tag_list, :art]) |> Map.new(fn {k, v} -> {to_string(k), v} end)

    case Repo.get_by(Post, title: attrs.title) do
      nil ->
        {:ok, post} = Posts.create_post(attrs)
        post

      existing ->
        {:ok, post} = Posts.update_post(existing, params)
        post
    end
  end

by_title = Map.new(seeded, &{&1.title, &1})

# Users, made the way a sign-in makes them. Sign in as them in dev at
# /dev/sign-in-as/austin?admin=true or /dev/sign-in-as/maya.
user = fn username, admin? ->
  # Admin rights come from being in the group passed as the admin group.
  groups = if admin?, do: ["seed-admins"], else: []

  {:ok, user} =
    Accounts.sign_in_from_claims(
      %{"sub" => "dev:" <> username, "preferred_username" => username, "groups" => groups},
      "seed-admins"
    )

  user
end

austin = user.("austin", true)
maya = user.("maya", false)

# A comment tree: {author, body, replies}. An author that's a user struct
# comments as that user; a string is an anonymous reader's name ("" for none).
seed_thread = fn seed_thread, post, parent, {author, body, replies} ->
  {attrs, opts} =
    case author do
      %Blog.Accounts.User{} = u -> {%{"body" => body}, [user: u]}
      name -> {%{"author" => name, "body" => body}, []}
    end

  {:ok, comment} =
    if parent,
      do: Discussions.create_reply(post, parent, attrs, opts),
      else: Discussions.create_comment(post, attrs, opts)

  Enum.each(replies, &seed_thread.(seed_thread, post, comment, &1))
  comment
end

react = fn target, counts ->
  for {kind, n} <- counts, i <- 1..n//1 do
    {:ok, _} = Discussions.toggle_reaction(target, "seed-reader-#{i}", kind)
  end
end

# Nine levels deep, so both the phone (3/4) and desktop (5/6) caps show up.
deep =
  Enum.reduce(9..1//-1, nil, fn level, inner ->
    author = Enum.at(["ada", maya, "grace", austin, ""], rem(level, 5))
    {author, "Level #{level}: and another thing about restarts.", List.wrap(inner)}
  end)

discussions = %{
  "Supervision Trees, From the Ground Up" => [
    {"ada", "The restart strategy table finally made :rest_for_one click for me.",
     [
       {austin,
        "That one took me the longest too. It's the strategy the blog's own services use.",
        [{"ada", "Oh nice, I'll go read that supervisor.", []}]},
       {maya, "Same. Would love a follow-up on DynamicSupervisor.", []}
     ]},
    deep,
    {"", "Anonymous question: how cheap is cheap? Is a process really a few KB?",
     [{austin, "About 2.6 KB on a 64-bit BEAM when it starts, growing as its heap does.", []}]},
    {maya, "The JavaScript comparison at the end is a nice touch.", []}
  ],
  "Pattern Matching Is Not Assignment" => [
    {"linus", "So `x = 1` then `1 = x` both work? That's wild.",
     [
       {austin, "Yes: the second is a match that succeeds. `2 = x` raises a MatchError.", []},
       {"", "The pin operator ^ is the next thing to read about.", []}
     ]}
  ],
  "Tags Are Just Strings (Until They Aren't)" => [
    {maya, "What about non-ASCII tags? \"café\" would lose its é.", []}
  ]
}

for {title, threads} <- discussions,
    post = by_title[title],
    Discussions.list_comments(post) == [] do
  comments = Enum.map(threads, &seed_thread.(seed_thread, post, nil, &1))
  react.(post, thumbs_up: 7, idea: 3, heart: 5, laugh: 1)
  react.(hd(comments), thumbs_up: 4, heart: 2)
  if length(comments) > 2, do: react.(Enum.at(comments, 2), confused: 2, laugh: 1)
end

IO.puts("""
Seeded #{length(seeded)} posts, #{length(Posts.list_tags(drafts?: true))} tags, users austin (admin) and maya.
Sign in (dev only): /dev/sign-in-as/austin?admin=true
""")
