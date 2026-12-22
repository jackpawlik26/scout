export default {
  fetch(request) {
    const url = new URL(request.url);
    url.protocol = "https:";
    url.hostname = "scoutformac.com";
    return Response.redirect(url, 301);
  },
};
