# Demo content for showing the blog off on a dev server: a blog that looks
# about a year old, with ordinary posts, readers and discussions. The
# fixture-style data for development lives in seeds.exs instead.
#
#     DATABASE_PATH=blog_demo.db mix demo.setup
#     DATABASE_PATH=blog_demo.db mix phx.server
#
# Sign in as the author at /dev/sign-in-as/austin?admin=true.
#
# Dates are relative to the first run, so the blog always looks recently
# active. Safe to run again: posts whose title exists are left alone, users
# are reused, and discussions are seeded only on posts without comments.
#
# Bodies use ~S""" so `#{` and backslashes stay literal.

import Ecto.Query

alias Blog.Repo
alias Blog.Posts
alias Blog.Posts.Post
alias Blog.Accounts
alias Blog.Accounts.User
alias Blog.Discussions
alias Blog.Discussions.Comment

now = DateTime.utc_now() |> DateTime.truncate(:second)

# A time `days` before now (negative is in the future), at `hour`:`minute` UTC.
at = fn days, hour, minute ->
  date = now |> DateTime.add(-days * 86_400) |> DateTime.to_date()
  DateTime.new!(date, Time.new!(hour, minute, 0))
end

posts = [
  %{
    title: "Starting Over With Phoenix",
    published_at: at.(402, 19, 40),
    tag_list: "meta, phoenix",
    art: "coffee",
    body: ~S"""
    I have started this blog three times. The first was a static site
    generator, the second a headless CMS, and both died the same way: the
    writing was easy and everything around it was someone else's problem.

    This time the blog is the project. It's a Phoenix app, written by hand,
    and the plan is to learn Elixir by building every piece a blog needs:
    posts, comments, sign-in, feeds and deploys.

    ## The rules

    1. Reading a post must be fast on a bad phone connection.
    2. Nothing interactive gets in the way of reading.
    3. If I can't explain a piece of the stack, I don't ship it.

    ## What's next

    Posts and a list of them first. Then Markdown, then discussions. I'll
    write up each piece as it lands, mostly so I remember why I did it.
    """
  },
  %{
    title: "Pattern Matching Changed How I Read Code",
    published_at: at.(318, 21, 5),
    tag_list: "elixir, fundamentals",
    body: ~S"""
    Coming from Python, I read `=` as assignment for the first two weeks.
    That works until it doesn't:

    ```elixir
    {:ok, post} = Posts.create_post(attrs)
    ```

    This line is an assertion. If `create_post/1` returns
    `{:error, changeset}`, the match fails and the process crashes. That
    turns out to be what you want in a seed script and almost never what you
    want in a controller.

    ## Function heads do the branching

    The bigger change is where the `if` statements went. Instead of
    checking a value inside one function, you write a clause per shape:

    ```elixir
    def handle_save({:ok, post}, socket), do: redirect_to(socket, post)
    def handle_save({:error, %Ecto.Changeset{} = cs}, socket), do: show_form(socket, cs)
    def handle_save({:error, reason}, socket), do: flash_error(socket, reason)
    ```

    Each clause reads like a row in a table. When I come back to the code a
    month later, I read the heads first and usually stop there.

    ## The pin operator

    `^` means "match against the value this variable already has" instead
    of rebinding it. I needed it the first time I wrote an Ecto query with a
    variable in it, and the compiler error told me so.
    """
  },
  %{
    title: "Notes From Learning Elixir as a Python Developer",
    published_at: at.(236, 17, 30),
    tag_list: "elixir, python, fundamentals",
    art: "bonsai",
    body: ~S"""
    A list of things that tripped me up, in the order they did.

    ## Lists aren't arrays

    `list[0]` doesn't work. Elixir lists are linked lists, so index access
    is linear and the syntax doesn't pretend otherwise. `Enum.at/2` exists,
    but needing it is usually a sign to pattern match the head instead.

    ## Strings are binaries

    Double quotes make a UTF-8 binary. Single quotes make a charlist, which
    is a list of integers and prints as text only by accident. I haven't
    needed a charlist outside of Erlang interop.

    ## Nothing mutates

    In Python I'd write:

    ```python
    if user.is_admin:
        context["can_edit"] = True
    ```

    In Elixir, the `if` returns a value and you rebind:

    ```elixir
    socket =
      if user.admin,
        do: assign(socket, :can_edit, true),
        else: socket
    ```

    Rebinding inside the `if` does nothing outside it. The compiler warns
    about the unused variable, which is how I learned this.

    ## What I didn't expect to like

    | Python habit         | Elixir replacement        |
    |----------------------|---------------------------|
    | `try`/`except` early | let it crash, supervise   |
    | classes for state    | a process, or just data   |
    | `for` with `append`  | `Enum.map`, `for` returns |

    The pipe operator gets the attention, but the supervision tree is the
    part I miss when I go back to Python.
    """
  },
  %{
    title: "Building Container Images in CI Without Docker",
    published_at: at.(171, 14, 15),
    tag_list: "deploy, ci, containers",
    art: "train",
    body: ~S"""
    My CI runners don't have a Docker daemon, and I don't want to give them
    one. Kaniko builds an image from a Dockerfile entirely in user space, so
    it runs as an ordinary job.

    ## The job

    ```yaml
    build:
      runs-on: node-alpine
      container:
        image: gcr.io/kaniko-project/executor:debug
      steps:
        - run: |
            /kaniko/executor \
              --context "$PWD" \
              --destination "$REGISTRY/blog:latest" \
              --destination "$REGISTRY/blog:${GITHUB_SHA::8}"
    ```

    Pull requests build with `--no-push`, so a broken Dockerfile fails the
    PR rather than the deploy.

    ## The bug that took an evening

    The first push from `main` produced an image whose database directory
    was empty, every time. Kaniko leaves its own container's mounts out of
    the image it builds, and its container mounts `/data`. My Dockerfile
    put the SQLite volume at `/data`.

    Moving the volume to `/var/lib/blog` fixed it. The lesson I took: when
    a build tool runs inside a container, its container's filesystem is part
    of your build.

    ## Tags

    A `v*` tag builds `:X.Y.Z` and `:X.Y`. `:latest` only ever follows
    `main`, so I can always tell what's running from the tag alone.
    """
  },
  %{
    title: "Syntax Highlighting at Build Time",
    published_at: at.(142, 20, 50),
    tag_list: "markdown, performance",
    art: "typewriter",
    body: ~S"""
    Most blogs highlight code in the browser with a script. This one does it
    on the server, when the Markdown renders, so a post with code is still a
    page with no JavaScript.

    ## How

    MDEx parses the Markdown, and Lumis highlights each code block with a
    tree-sitter grammar. The output is plain `<span>`s with classes:

    ```html
    <span class="keyword">def</span> <span class="function">render</span>(post)
    ```

    The colours live in the theme CSS as custom properties, so light and
    dark mode both work without a second stylesheet.

    ## The cost

    Highlighted code is mostly markup. A 40-line Elixir block grows about
    three times when highlighted. That matters on a blog that tries to fit
    each page in the first 14 KB round trip, so the editor shows a budget
    bar with the post's compressed size.

    ## Languages

    Each grammar is its own small dependency, compiled to WebAssembly. A
    language without a grammar still renders, just as plain, unhighlighted
    code. Adding one is a line in `mix.exs`.
    """
  },
  %{
    title: "What I Got Wrong About GenServers",
    published_at: at.(113, 18, 0),
    tag_list: "elixir, otp",
    art: "newtons-cradle",
    body: ~S"""
    For the first month I made a GenServer for everything that had state.
    Most of them shouldn't have existed.

    ## A GenServer is a bottleneck by design

    It handles one message at a time. That's the point when you need to
    serialize access to something, and a problem when you don't. My first
    post cache was a GenServer, so every page view waited in one mailbox.

    The fix was an ETS table that the GenServer owns but doesn't guard:

    ```elixir
    :ets.new(:post_cache, [:named_table, :set, :public, read_concurrency: true])
    ```

    Readers hit the table directly. The process exists only to create the
    table and to keep it alive.

    ## Not everything needs a process

    > Use processes for runtime concerns, not for code organization.

    Data that doesn't change at runtime belongs in a module attribute or a
    plain function. Data that changes but doesn't need coordination belongs
    in ETS or `:persistent_term`.

    ## What I use them for now

    - Owning an ETS table.
    - Periodic work, like pruning old rate-limit counters.
    - Anything that must happen one at a time, like a counter.
    """
  },
  %{
    title: "Single Sign-On for a One-Author Blog",
    published_at: at.(77, 16, 20),
    tag_list: "auth, oidc, phoenix",
    art: "radar",
    body: ~S"""
    The blog has exactly one author and a handful of regular commenters. A
    password table for that felt like a liability, so sign-in goes through
    the identity provider I already run.

    ## The shape of it

    - There is no sign-up page. Accounts are made in the identity provider.
    - Signing in is OpenID Connect, handled by `oidcc_plug`.
    - Admin rights come from a group claim, not a column I toggle by hand.

    ```elixir
    admin: admin_group in List.wrap(claims["groups"])
    ```

    The `List.wrap/1` is there because a provider may send one group as a
    string instead of a list.

    ## Anonymous comments still work

    Readers who aren't signed in can comment with any name, except one that
    belongs to a member. The check is case-insensitive, so nobody can post
    as `Austin` either.

    ## The sign-in link

    It's a small muted `signin/` in the header and nowhere else. Members know
    where it is, and nobody else is invited to make an account that doesn't
    exist.
    """
  },
  %{
    title: "Threaded Comments in LiveView",
    published_at: at.(59, 19, 10),
    tag_list: "liveview, ecto",
    body: ~S"""
    Comments got replies this week. Storing a thread is the easy part:

    ```elixir
    belongs_to :parent, Comment
    ```

    Rendering one well is where the time went.

    ## Building the tree

    The query fetches every comment on the post, oldest first, in one go.
    The tree is built in memory by grouping on `parent_id`. A post with a
    few hundred comments is still one query and a few milliseconds.

    ## Depth

    Indentation runs out of screen quickly. Replies indent up to five levels
    on a desktop and three on a phone. Past that, the thread continues on
    its own page with a "continue this thread" link, the way old forums did
    it.

    ## Live updates

    Each discussion page subscribes to its post's PubSub topic. A new
    comment is broadcast once and inserted into every open page:

    ```elixir
    def handle_info({:comment_created, comment}, socket) do
      {:noreply, stream_insert(socket, :comments, comment)}
    end
    ```

    The reader pages themselves stay static. The discussion is one link away,
    so a post never pays for a websocket it doesn't use.
    """
  },
  %{
    title: "Server-Side Analytics Without a Script Tag",
    published_at: at.(41, 15, 0),
    tag_list: "analytics, privacy, phoenix",
    art: "sparkline",
    body: ~S"""
    I wanted to know which posts people read without adding a script to
    pages that have none. Plausible has an Events API, so the server sends
    the page view instead of the browser.

    ## The request

    ```elixir
    Req.post(url <> "/api/event",
      headers: [
        {"user-agent", reader_user_agent},
        {"x-forwarded-for", reader_ip}
      ],
      json: %{name: "pageview", url: page_url, domain: domain, referrer: referrer}
    )
    ```

    The `x-forwarded-for` header matters. Without it, every visit comes
    from the blog's own IP, and Plausible counts one visitor or throws the
    events away as bot traffic.

    ## Keeping it out of the way

    The request goes out from a supervised task, so a slow analytics server
    never holds up a page. Bots are filtered by User-Agent before anything
    is sent.

    ## Live navigation

    LiveView pages change without a full page load. The socket's connect
    params say whether the page was reached by live navigation, and only
    those mounts send a page view. Counting every mount would count each
    reconnect as a visit.
    """
  },
  %{
    title: "Rate Limiting Comments With a Sliding Window",
    published_at: at.(26, 20, 30),
    tag_list: "elixir, security",
    body: ~S"""
    Anonymous comments invite spam. The limits are small: five comments a
    minute and twenty an hour per reader, and thirty reactions a minute.

    ## Fixed windows leak

    My first version counted per calendar minute. CI caught the problem: a
    burst that starts at 12:00:59 gets five comments in that minute and five
    more at 12:01:00. Ten comments in two seconds, both windows happy.

    ## Sliding windows don't

    A sliding window weighs the previous window by how much of it still
    overlaps the last 60 seconds. Hammer does this with an ETS backend, so
    there's no extra service to run.

    ```elixir
    case Blog.RateLimiter.hit({:comment, ip, scale}, scale, limit) do
      {:allow, _count} -> :ok
      {:deny, retry_ms} -> {:error, {:rate_limited, retry_ms}}
    end
    ```

    ## Validate first

    An invalid comment doesn't count against the limit. Someone who submits
    an empty form three times shouldn't be locked out for a typo.

    ## Behind a proxy

    Every request arrives from the reverse proxy's IP, so the blog reads the
    reader's address from a header the proxy sets. Without that, all readers
    share one budget.
    """
  },
  %{
    title: "SQLite in Production: What It Asks of You",
    published_at: at.(12, 13, 45),
    tag_list: "sqlite, ecto, ops",
    art: "uptime-bar",
    body: ~S"""
    This blog runs on SQLite. One file, one container, no database server.
    For a site this size it's the right call, but it does ask a few things.

    ## Turn on WAL

    Write-ahead logging lets readers keep reading while a write is in
    progress. `ecto_sqlite3` enables it by default, but check:

    ```sql
    PRAGMA journal_mode;
    -- wal
    ```

    ## One writer

    SQLite takes one write at a time. A blog writes rarely, so the pool of
    five connections mostly reads. If writes ever pile up, the symptom is
    `database is locked`, and the fix is a busy timeout, not a bigger pool.

    ## Backups

    Copying the file while the app runs can capture a half-written page. Use
    the backup command instead:

    ```shell
    sqlite3 /var/lib/blog/blog.db ".backup '/backups/blog-$(date +%F).db'"
    ```

    ## Migrations

    The container doesn't migrate on start. Deploying a release with
    migrations means running `bin/migrate` first. I'd rather run that by
    hand than have two containers race each other on boot.
    """
  },
  %{
    title: "Why This Blog Ships Without JavaScript (Mostly)",
    published_at: at.(4, 18, 25),
    tag_list: "14kb, performance, phoenix",
    body: ~S"""
    A post on this blog is a single HTML response with its CSS inlined. No
    stylesheet request, no script, no web font. On a slow connection the
    whole page arrives in the first round trip.

    ## The 14 KB number

    A new TCP connection starts by sending about ten packets before it waits
    for an acknowledgement. That's roughly 14 KB. A page whose compressed
    HTML fits in that renders without a second round trip.

    ## Where the JavaScript went

    | Page            | Kind      | Script                 |
    |-----------------|-----------|------------------------|
    | A post          | static    | none (or art, if any)  |
    | The about page  | static    | none                   |
    | The posts list  | LiveView  | yes, for search        |
    | A discussion    | LiveView  | yes, for live comments |
    | The editor      | LiveView  | yes                    |

    Everything interactive is its own page. Reading never waits for it.

    ## The exception

    Some posts end with a small ASCII animation. It loads as a deferred
    module after the page paints, and the editor's budget bar counts it, so
    I can see what each piece costs before I publish.

    ## Was it worth it

    The constraint did more for the design than any style guide. When a page
    has to fit in 14 KB, every element has to earn its place.
    """
  },
  # A draft: only an admin sees it, in the posts list and at its URL.
  %{
    title: "Soft-Deleting Comments Without Breaking Threads",
    published_at: nil,
    tag_list: "ecto, liveview",
    body: ~S"""
    Deleting a comment today deletes its replies too. That's wrong for a
    thread: the replies were written by other people.

    ## Options

    - Keep the row, blank the body, show "[deleted]".
    - Keep the row and the body, hide it from everyone but admins.

    TODO: decide, then write up the migration.
    """
  },
  # Scheduled: it goes live by itself five days after the seed run.
  %{
    title: "A Table of Contents That Fits the Budget",
    published_at: at.(-5, 9, 0),
    tag_list: "14kb, markdown",
    art: "file-tree",
    body: ~S"""
    Long posts need a table of contents, and a table of contents is more
    markup on a page that's already counting bytes.

    ## The plan

    Generate it from the headings at render time, as a plain nested list
    with anchor links. No script, no sticky sidebar.

    ## The numbers

    A post with twenty headings adds about 600 bytes compressed. That's
    affordable, so every post with more than four headings gets one.
    """
  }
]

seeded =
  for attrs <- posts do
    case Repo.get_by(Post, title: attrs.title) do
      nil ->
        {:ok, post} = Posts.create_post(attrs)
        post

      existing ->
        existing
    end
  end

by_title = Map.new(seeded, &{&1.title, &1})

# Placeholder text for /about, published so readers see it. Only a blank
# about post is filled: written copy is never replaced.
case Posts.get_about(drafts?: true) do
  %Post{body: body} = about when body in [nil, ""] ->
    {:ok, _} =
      Posts.update_post(about, %{
        body: ~S"""
        Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod
        tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim
        veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea
        commodo consequat.

        ## Duis aute irure

        Duis aute irure dolor in reprehenderit in voluptate velit esse cillum
        dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non
        proident, sunt in culpa qui officia deserunt mollit anim id est laborum.

        - Curabitur pretium tincidunt lacus.
        - Nulla gravida orci a odio.
        - Nullam varius, turpis et commodo pharetra.

        ## Sed ut perspiciatis

        Sed ut perspiciatis unde omnis iste natus error sit voluptatem
        accusantium doloremque laudantium, totam rem aperiam, eaque ipsa quae ab
        illo inventore veritatis et quasi architecto beatae vitae dicta sunt
        explicabo.
        """,
        published_at: at.(402, 19, 0)
      })

  _ ->
    :ok
end

# Members, made the way an OpenID Connect sign-in makes them. A username that
# already exists is reused.
member = fn username, name, admin? ->
  case Repo.get_by(User, username_key: User.username_key(username)) do
    %User{} = user ->
      user

    nil ->
      claims = %{
        "sub" => "dev:" <> username,
        "preferred_username" => username,
        "name" => name,
        "groups" => if(admin?, do: ["demo-admins"], else: [])
      }

      {:ok, user} = Accounts.sign_in_from_claims(claims, "demo-admins")
      user
  end
end

austin = member.("austin", "Austin Colt", true)
maya = member.("maya", "Maya Lindqvist", false)
devon = member.("devon", "Devon Okafor", false)
priya = member.("priya", "Priya Raman", false)

# A comment: {author, hours after the post (or its parent), body, replies}.
# A user struct comments as that member; a string is an anonymous reader's
# name, and "" leaves it blank.
seed_comment = fn seed_comment, post, parent, {author, hours, body, replies} ->
  {attrs, opts} =
    case author do
      %User{} = user -> {%{"body" => body}, [user: user]}
      name -> {%{"author" => name, "body" => body}, []}
    end

  {:ok, comment} =
    if parent,
      do: Discussions.create_reply(post, parent, attrs, opts),
      else: Discussions.create_comment(post, attrs, opts)

  # Backdate it, so the discussion happened after the post went up.
  base =
    if parent,
      do: parent.inserted_at,
      else: post.published_at |> DateTime.to_naive() |> NaiveDateTime.truncate(:second)

  inserted_at = NaiveDateTime.add(base, round(hours * 3600))

  Repo.update_all(from(c in Comment, where: c.id == ^comment.id),
    set: [inserted_at: inserted_at, updated_at: inserted_at]
  )

  comment = %{comment | inserted_at: inserted_at}
  children = Enum.map(replies, &seed_comment.(seed_comment, post, comment, &1))
  {comment, children}
end

# Reactions from distinct readers, `n` of each kind.
react = fn target, counts ->
  for {kind, n} <- counts, i <- 1..n//1 do
    {:ok, _} = Discussions.toggle_reaction(target, "demo-reader-#{i}", kind)
  end
end

discussions = %{
  "Starting Over With Phoenix" => {
    [thumbs_up: 9, heart: 4],
    [
      {"Tomás R.", 5,
       "Third time's the charm. The \"if I can't explain it, I don't ship it\" rule is a good one.",
       [
         {austin, 2, "It's already slowed me down twice. Both times it was worth it.", []}
       ]},
      {maya, 26, "Subscribed. Curious how you'll handle comments without a JS framework.", []}
    ]
  },
  "Pattern Matching Changed How I Read Code" => {
    [thumbs_up: 12, idea: 6, heart: 2],
    [
      {"rg", 3,
       "The table comparison for function heads is exactly right. I read the heads of a module like a spec now.",
       []},
      {devon, 9,
       "Worth adding that clause order matters: put the bare `{:error, reason}` clause first and the changeset clause never matches.",
       [
         {austin, 4,
          "Good point. The compiler warns about it, which is how I found out the first time.",
          [
            {devon, 1, "Only when it can prove the clause is unreachable. Not always.", []}
          ]}
       ]},
      {"", 30, "The pin operator section could be its own post.", []}
    ]
  },
  "Notes From Learning Elixir as a Python Developer" => {
    [thumbs_up: 21, idea: 8, heart: 7, laugh: 2],
    [
      {priya, 2,
       "\"Prints as text only by accident\" is the best description of charlists I've read.",
       [
         {maya, 3, "Until `IEx` shows you `~c\"abc\"` and you briefly question everything.", []}
       ]},
      {"Hannah", 18,
       "Coming from Django, the thing I miss most is the admin. Anything like that in Phoenix?",
       [
         {austin, 5,
          "Not built in. Backpex and Kaffy exist, but for one author a LiveView editor was less work than learning either.",
          []},
         {"kenji", 11, "Second Backpex. It's grown a lot this year.", []}
       ]},
      {devon, 40,
       "The supervision tree is the part I miss too. Python's asyncio has nothing like it.", []}
    ]
  },
  "Building Container Images in CI Without Docker" => {
    [thumbs_up: 15, idea: 9],
    [
      {"marek", 6, "The /data mount thing is brutal. Did anything in the Kaniko logs hint at it?",
       [
         {austin, 3,
          "Nothing. The build succeeded, the image just didn't have the directory. I found it by diffing `docker image inspect` output between a local build and the CI one.",
          []}
       ]},
      {priya, 20,
       "Worth knowing that Google archived Kaniko. There's a community fork, and Buildah works the same way if you need a replacement.",
       [
         {austin, 7, "Good to know. I'll look at Buildah before the next big CI change.", []}
       ]}
    ]
  },
  "Syntax Highlighting at Build Time" => {
    [thumbs_up: 8, idea: 3],
    [
      {"lena", 4,
       "Three times bigger is more than I'd have guessed. Did you try a smaller set of token classes?",
       [
         {austin, 6,
          "Not yet. Merging the rarely styled tokens into their parents would probably save a third.",
          []}
       ]}
    ]
  },
  "What I Got Wrong About GenServers" => {
    [thumbs_up: 18, idea: 11, heart: 3],
    [
      {devon, 3,
       "\"Use processes for runtime concerns, not for code organization\" should be printed on the inside of every Elixir book's cover.",
       []},
      {"Sam", 14,
       "Doesn't a public ETS table mean any process can write to it? How do you stop that?",
       [
         {austin, 4,
          "Nothing stops it. Only the cache module writes, by convention. `:protected` would enforce it, but then only the owner can write, and the writer isn't always the owner here.",
          [
            {"Sam", 2, "Makes sense. Convention it is.", []},
            {maya, 6,
             "We use `:protected` plus a cast to the owner for writes. Slower writes, but writes are rare.",
             []}
          ]}
       ]},
      {"", 50, "A follow-up on :persistent_term would be great. When is it better than ETS?", []}
    ]
  },
  "Single Sign-On for a One-Author Blog" => {
    [thumbs_up: 10, idea: 4],
    [
      {maya, 3,
       "I like that the sign-in link is easy to miss. Most blogs beg you to make an account.",
       []},
      {"jb", 10, "Did you consider passkeys instead?",
       [
         {austin, 3,
          "The identity provider does passkeys, so I get them for free through OIDC. That's half the reason to delegate sign-in.",
          []}
       ]}
    ]
  },
  "Threaded Comments in LiveView" => {
    [thumbs_up: 14, idea: 5, heart: 2],
    [
      {priya, 2,
       "Five levels on desktop is about right. Reddit's endless indentation is unreadable.",
       [
         {devon, 3, "Hacker News manages fine with unlimited depth, though.",
          [
            {priya, 1, "HN indents 40px per level and wraps at about 30 characters by level 10.",
             [
               {devon, 2, "Fair. I take it back.",
                [
                  {"", 5, "This thread is a live demo of the depth limit.", []}
                ]}
             ]}
          ]}
       ]},
      {"Tomás R.", 20, "Is the tree built on every new comment, or just inserted?",
       [
         {austin, 2,
          "Inserted. The full build only happens on mount. A new reply goes in under its parent with `stream_insert`.",
          []}
       ]}
    ]
  },
  "Server-Side Analytics Without a Script Tag" => {
    [thumbs_up: 11, idea: 7],
    [
      {"Elif", 5, "Doesn't sending the reader's IP to Plausible defeat the privacy point?",
       [
         {austin, 3,
          "Plausible hashes it with a daily salt and doesn't store it. It's the same IP a browser would send if the script ran on the page.",
          []}
       ]},
      {maya, 12, "Neat trick with the live-navigation connect param.", []}
    ]
  },
  "Rate Limiting Comments With a Sliding Window" => {
    [thumbs_up: 9, idea: 6, laugh: 1],
    [
      {devon, 4,
       "Nice catch from CI. Fixed windows are one of those bugs that look fine in every test that doesn't straddle a boundary.",
       []},
      {"kenji", 9, "What happens when someone hits the limit? Is the comment lost?",
       [
         {austin, 2,
          "The form keeps what they typed and says how long to wait. Nothing is saved until they submit again.",
          []}
       ]}
    ]
  },
  "SQLite in Production: What It Asks of You" => {
    [thumbs_up: 16, idea: 9, heart: 4],
    [
      {priya, 3,
       "Litestream would give you continuous backups to object storage with almost no setup.",
       [
         {austin, 5,
          "It's on the list. A nightly `.backup` is fine for a blog that changes a few times a week, but continuous would be nicer.",
          []}
       ]},
      {"Ola", 8,
       "Good call on not migrating on boot. Learned that one the hard way with two replicas.",
       []},
      {"", 26, "What busy timeout do you use?",
       [
         {austin, 1, "The ecto_sqlite3 default of 2 seconds. It hasn't been hit yet.", []}
       ]}
    ]
  },
  "Why This Blog Ships Without JavaScript (Mostly)" => {
    [thumbs_up: 7, heart: 5, idea: 2],
    [
      {maya, 1, "Loads instantly on my phone on a train. Can confirm.", []},
      {"lena", 6, "Does the inlined CSS hurt caching? Every page sends the stylesheet again.",
       [
         {austin, 2,
          "It does, but it's under 3 KB compressed. One extra request costs more than that on a cold connection.",
          []}
       ]}
    ]
  }
}

for {title, {post_reactions, threads}} <- discussions,
    post = by_title[title],
    post.published_at,
    Discussions.list_comments(post) == [] do
  comments = Enum.map(threads, &seed_comment.(seed_comment, post, nil, &1))
  react.(post, post_reactions)

  # The first comment on each post gets a few reactions; the rest get fewer.
  comments
  |> Enum.with_index()
  |> Enum.each(fn {{comment, _replies}, i} ->
    react.(comment, if(i == 0, do: [thumbs_up: 4, heart: 1], else: [thumbs_up: rem(i * 3, 4)]))
  end)
end

IO.puts("""
Demo seeded: #{length(seeded)} posts, members austin (admin), maya, devon, priya.
""")
