FROM public.ecr.aws/amazonlinux/amazonlinux:2027-minimal

ARG EMULATOR_ARCH=x86_64
# Pinned because patch releases include fidelity fixes that can change test results.
# Versions: https://downloads.aws.com/aws-emulator/packages/aws-emulator/LTS/versions.json
ARG EMULATOR_VERSION=1.0.1046
ADD https://downloads.aws.com/aws-emulator/packages/aws-emulator/LTS/aws-emulator-${EMULATOR_VERSION}-1-${EMULATOR_ARCH}.rpm /tmp/aws-emulator.rpm
RUN rpm -i /tmp/aws-emulator.rpm && rm /tmp/aws-emulator.rpm \
    && mkdir -p /home/emulator && chown 1000 /home/emulator

USER 1000
ENV HOME=/home/emulator
EXPOSE 9297
ENTRYPOINT ["aws-emulator", "-b", "0.0.0.0", "--auth", "on", "--telemetry", "off"]
