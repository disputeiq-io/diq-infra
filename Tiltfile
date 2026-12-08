# DisputeIQ Local Inner-Loop Tiltfile
# Deploys Kubernetes manifests under k8s/ with fast container live_update rules.

allow_k8s_contexts(['rancher-desktop', 'docker-desktop', 'kind-disputeiq'])

k8s_yaml(kustomize('k8s'))

docker_build(
    'disputeiq/diq-web:local',
    context='../diq-web',
    dockerfile='../diq-web/Dockerfile',
    live_update=[
        sync('../diq-web/dist', '/usr/share/nginx/html'),
    ],
)

JAVA_SERVICES = [
    'diq-gateway',
    'diq-dispute-service',
    'diq-document-service',
    'diq-knowledge-service',
    'diq-agent-service',
    'diq-notification-service',
    'diq-tenant-service',
    'diq-network-simulator',
]

for svc in JAVA_SERVICES:
    docker_build(
        'disputeiq/' + svc + ':local',
        context='../' + svc,
        dockerfile='../' + svc + '/Dockerfile',
        ignore=['../' + svc + '/.git', '../' + svc + '/.gradle'],
        live_update=[
            sync('../' + svc + '/build/libs/' + svc + '-0.1.0-SNAPSHOT.jar', '/app/app.jar'),
            restart_container(),
        ],
    )

k8s_resource(
    'diq-web',
    port_forwards=['5173:80'],
    labels=['frontend'],
)

k8s_resource(
    'diq-gateway',
    port_forwards=['8080:8080'],
    labels=['backend'],
)

local_resource(
    'check-jdk21-and-gradle',
    cmd='powershell -NoProfile -Command "& \'../diq-standards/scripts/ensure-toolchain.ps1\'"',
    labels=['toolchain'],
)

local_resource(
    'seed-demo-data',
    cmd='powershell -NoProfile -File ./scripts/seed-demo-data.ps1 -GatewayUrl http://localhost:8080',
    resource_deps=['diq-gateway'],
    auto_init=False,
    trigger_mode=TRIGGER_MODE_MANUAL,
    labels=['seed'],
)
