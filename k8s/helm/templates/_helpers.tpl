{{/* Helpers for the campus-event-monitoring chart (Phase 4). */}}
{{- define "campus.name" -}}
{{- .Chart.Name -}}
{{- end -}}

{{- define "campus.namespace" -}}
{{- .Values.namespace -}}
{{- end -}}

{{/* Pod securityContext shared by every workload (PSS restricted). */}}
{{- define "campus.podSecurityContext" -}}
runAsNonRoot: {{ .Values.security.runAsNonRoot }}
runAsUser: {{ .Values.security.runAsUser }}
runAsGroup: {{ .Values.security.runAsGroup }}
fsGroup: {{ .Values.security.fsGroup }}
seccompProfile:
  type: {{ .Values.security.seccompProfile }}
{{- end -}}

{{/* Container securityContext shared by every container (PSS restricted). */}}
{{- define "campus.containerSecurityContext" -}}
allowPrivilegeEscalation: {{ .Values.security.allowPrivilegeEscalation }}
readOnlyRootFilesystem: {{ .Values.security.readOnlyRootFilesystem }}
runAsNonRoot: {{ .Values.security.runAsNonRoot }}
runAsUser: {{ .Values.security.runAsUser }}
runAsGroup: {{ .Values.security.runAsGroup }}
capabilities:
  drop:
    {{- range .Values.security.dropCapabilities }}
    - {{ . | quote }}
    {{- end }}
seccompProfile:
  type: {{ .Values.security.seccompProfile }}
{{- end -}}

{{/* Writable /tmp (read-only root FS needs a tmpfs for temp files). */}}
{{- define "campus.tmpVolume" -}}
- name: tmp
  emptyDir:
    sizeLimit: 64Mi
{{- end -}}
