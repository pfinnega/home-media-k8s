# Optional monitoring

`monitoring-app.yaml` creates an Argo CD Application for `kube-prometheus-stack` 96.9.3. It has no automated sync policy and is intentionally not deployed by default on the 8 GB Raspberry Pi.

To enable it after the media stack is stable, open the `monitoring` Application in Argo CD and manually Sync it. The values enable Prometheus, Grafana, Alertmanager, kube-state-metrics and node-exporter with modest resource requests and a seven-day Prometheus retention period. Add `grafana.home.arpa` to the router's local DNS records, pointing to the Pi's reserved LAN IP; Grafana is exposed through the bundled Traefik ingress.

Monitor memory and CPU after enabling. If the node becomes resource constrained, disable Grafana or Alertmanager first. Grafana persistence is disabled in this starter configuration; dashboards and data may be lost when its pod is recreated. Prometheus persistence is also not configured yet, so this is operational monitoring rather than a durable metrics archive.
