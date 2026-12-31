// TapCap's docs: clips play when clicked and pause when clicked again. Starting one pauses the others, so
// only one moves at a time.
document.querySelectorAll(".clip").forEach((clip) => {
    const video = clip.querySelector("video");

    clip.querySelector(".stage").addEventListener("click", () => {
        if (!video.paused) {
            video.pause();
            return;
        }

        document.querySelectorAll(".clip video").forEach((other) => {
            if (other !== video) {
                other.pause();
            }
        });

        video.play();
    });

    video.addEventListener("play", () => {
        clip.classList.add("playing");
    });

    video.addEventListener("pause", () => {
        clip.classList.remove("playing");
    });
});

// The light and dark button. The theme in effect is on the page's root element (set before the page draws,
// by the script in its head). A choice is remembered; without one, the page follows the system as it changes.
const system = window.matchMedia("(prefers-color-scheme: dark)");

document.querySelector(".theme").addEventListener("click", () => {
    const theme = document.documentElement.dataset.theme === "dark" ? "light" : "dark";
    document.documentElement.dataset.theme = theme;
    localStorage.setItem("theme", theme);
});

system.addEventListener("change", () => {
    if (!localStorage.getItem("theme")) {
        document.documentElement.dataset.theme = system.matches ? "dark" : "light";
    }
});

// The help pages' table of contents, in the sidebar: every page, with this page's sections under it. Built
// here so the list of pages is kept in one place. On a narrow window it folds into a Contents menu.
const toc = document.querySelector(".toc");

if (toc) {
    const pages = [
        ["index.html", "Overview"],
        ["getting-started.html", "Get Started"],
        ["app-store-previews.html", "App Store Previews"],
        ["projects.html", "Projects"],
        ["interface.html", "The Interface"],
        ["recording.html", "Recording"],
        ["precise-touches.html", "Precise Touches"],
        ["customizing.html", "Customizing"],
        ["styles.html", "Styles"],
        ["outputs.html", "Outputs"],
        ["ai-agents.html", "AI Agents"],
        ["command-line.html", "TapCap CLI"],
        ["help.html", "Help"],
    ];
    const here = location.pathname.split("/").pop() || "index.html";
    const narrow = window.matchMedia("(max-width: 860px)");
    const contents = document.createElement("details");
    const summary = document.createElement("summary");
    const list = document.createElement("ul");
    summary.textContent = "Contents";
    contents.append(summary, list);

    pages.forEach(([file, title]) => {
        const item = document.createElement("li");
        const link = document.createElement("a");
        link.href = file;
        link.textContent = title;
        item.append(link);

        // This page: marked, with a link to each of its sections.
        if (file === here) {
            link.setAttribute("aria-current", "page");
            const sections = document.querySelectorAll("main section[id] > h2");

            if (sections.length > 0) {
                const sublist = document.createElement("ul");

                sections.forEach((heading) => {
                    const sectionItem = document.createElement("li");
                    const sectionLink = document.createElement("a");
                    sectionLink.href = "#" + heading.parentElement.id;
                    sectionLink.textContent = heading.textContent;
                    sectionItem.append(sectionLink);
                    sublist.append(sectionItem);
                });

                item.append(sublist);
            }
        }

        list.append(item);
    });

    toc.append(contents);

    // Open beside the page; folded away above it on a narrow window, until it's opened.
    contents.open = !narrow.matches;

    narrow.addEventListener("change", () => {
        contents.open = !narrow.matches;
    });
}

// A copy button on every code block, like GitHub's. A listing, such as a folder's contents, isn't something to
// copy, so it doesn't get one. The button shows a check mark for a moment once it's copied.
const copyIcon = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>`;
const copiedIcon = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 12.5l5 5L20 6.5"/></svg>`;

document.querySelectorAll("pre:not(.listing)").forEach((block) => {
    const text = block.textContent;
    const frame = document.createElement("div");
    const button = document.createElement("button");
    let reset;

    function show(icon, label) {
        button.innerHTML = icon;
        button.title = label;
        button.setAttribute("aria-label", label);
    }

    frame.className = "code";
    button.className = "copy";
    button.type = "button";
    show(copyIcon, "Copy");
    block.replaceWith(frame);
    frame.append(block, button);

    button.addEventListener("click", async () => {
        try {
            await navigator.clipboard.writeText(text);
            show(copiedIcon, "Copied");
        } catch {
            show(copyIcon, "Couldn't copy");
        }

        clearTimeout(reset);

        reset = setTimeout(() => {
            show(copyIcon, "Copy");
        }, 2000);
    });
});
