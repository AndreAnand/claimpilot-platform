{{/* Common labels. Service names are fixed (legacy-api, claims-mcp, ...) to match the Compose stack and smoke.py. */}}
{{- define "cp.labels" -}}
app.kubernetes.io/part-of: claimpilot
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end }}

{{- define "cp.selector" -}}
app.kubernetes.io/part-of: claimpilot
app.kubernetes.io/component: {{ . }}
{{- end }}

{{- define "cp.secretName" -}}
{{- default "claimpilot-secrets" .Values.secrets.existingSecret -}}
{{- end }}

{{- define "cp.podSecurity" -}}
securityContext:
  seccompProfile: { type: RuntimeDefault }
automountServiceAccountToken: false
enableServiceLinks: false
{{- end }}

{{/* Wait until the seed job has created the read-only warehouse role (the last thing it does). */}}
{{- define "cp.waitForSeed" -}}
- name: wait-for-seed
  image: {{ .Values.postgres.image }}
  imagePullPolicy: {{ .Values.global.imagePullPolicy }}
  command: ["sh", "-c"]
  args:
    - |
      until [ "$(psql -h postgres -U "$PGUSER" -d "$PGDATABASE" -tAc "select 1 from pg_roles where rolname='$RO_USER'" 2>/dev/null)" = "1" ]; do
        echo "waiting for seed"; sleep 3
      done
  env:
    - { name: PGUSER, valueFrom: { secretKeyRef: { name: {{ include "cp.secretName" . }}, key: POSTGRES_USER } } }
    - { name: PGPASSWORD, valueFrom: { secretKeyRef: { name: {{ include "cp.secretName" . }}, key: POSTGRES_PASSWORD } } }
    - { name: PGDATABASE, valueFrom: { secretKeyRef: { name: {{ include "cp.secretName" . }}, key: POSTGRES_DB } } }
    - { name: RO_USER, valueFrom: { secretKeyRef: { name: {{ include "cp.secretName" . }}, key: WAREHOUSE_RO_USER } } }
  securityContext:
    runAsNonRoot: true
    runAsUser: 70
    allowPrivilegeEscalation: false
    readOnlyRootFilesystem: true
    capabilities: { drop: ["ALL"] }
  resources: { requests: { cpu: 10m, memory: 16Mi }, limits: { memory: 64Mi } }
{{- end }}
