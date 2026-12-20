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
