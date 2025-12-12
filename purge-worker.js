export default {
    async fetch(request, env) {
        const url = new URL(request.url);

        if (url.searchParams.get("secret") !== env.WEBHOOK_SECRET) {
            return new Response("Unauthorized", {status: 403});
        }

        const purgeUrl = `https://api.cloudflare.com/client/v4/zones/${env.ZONE_ID}/purge_cache`;

        const response = await fetch(purgeUrl, {
            method: "POST",
            headers: {
                "Authorization": `Bearer ${env.CF_API_TOKEN}`,
                "Content-Type": "application/json"
            },
            body: JSON.stringify({purge_everything: true})
        });

        const result = await response.json();

        if (result.success) {
            return new Response("Cache Purged Successfully", {status: 200});
        }

        return new Response(JSON.stringify(result), {status: 500});
    }
};
