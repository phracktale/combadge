#include "controller.h"

namespace skald {

void Controller::update(bool touched, uint32_t nowMs, const Context& context) {
    Gesture gesture = detector_.update(touched, nowMs);
    if (gesture != Gesture::None) {
        onGesture(gesture, nowMs, context);
    }
    onTick(nowMs, context);
}

void Controller::onGesture(Gesture gesture, uint32_t nowMs, const Context& context) {
    switch (state_) {
        case State::Idle:
            if (gesture == Gesture::DoubleTap) {
                startRecording(nowMs, context);
            } else if (gesture == Gesture::Tap) {
                feedback_ = Feedback::Alive;
            } else if (gesture == Gesture::VeryLongPress) {
                enter(State::Config, nowMs);
            }
            break;

        case State::Recording:
            if (gesture == Gesture::Tap) {
                // Juste après le démarrage, un troisième tapotement « de trop »
                // ne doit pas arrêter l'enregistrement.
                bool guardOver = nowMs - stateSinceMs_ >= config_.startGuardMs;
                if (guardOver) {
                    stopRecording(nowMs, context);
                    // Si ce tapotement est le premier d'un double tapotement fait
                    // par habitude, le second ne doit pas relancer l'enregistrement.
                    detector_.reset();
                }
            } else if (gesture == Gesture::LongPress) {
                enter(State::Paused, nowMs);
            }
            break;

        case State::Paused:
            if (gesture == Gesture::Tap) {
                // On arrête pour de bon. Le détecteur n'est pas remis à zéro :
                // si un second tapotement suit, il relancera l'enregistrement.
                stopRecording(nowMs, context);
            } else if (gesture == Gesture::DoubleTap) {
                startRecording(nowMs, context);
            }
            break;

        case State::Syncing:
            // Enregistrer est toujours prioritaire sur l'envoi.
            if (gesture == Gesture::DoubleTap) {
                startRecording(nowMs, context);
            }
            break;

        case State::Config:
            if (gesture == Gesture::DoubleTap) {
                startRecording(nowMs, context);
            } else if (gesture == Gesture::VeryLongPress) {
                enter(State::Idle, nowMs);
            }
            break;
    }
}

void Controller::onTick(uint32_t nowMs, const Context& context) {
    switch (state_) {
        case State::Idle: {
            // Insigne jamais configuré : on ouvre le mode réglage une fois.
            if (!context.provisioned && !configOffered_) {
                enter(State::Config, nowMs);
                break;
            }
            // Des enregistrements attendent : on retente l'envoi de temps en temps.
            bool retryDue = !syncAttempted_ || nowMs - lastSyncAttemptMs_ >= config_.syncRetryMs;
            if (context.provisioned && context.hasPendingFiles && retryDue) {
                enter(State::Syncing, nowMs);
            }
            break;
        }

        case State::Recording:
            if (context.batteryLow) {
                // On arrête proprement avant que la batterie ne coupe.
                feedback_ = Feedback::Refused;
                enter(State::Idle, nowMs);
            }
            break;

        case State::Paused:
            if (nowMs - stateSinceMs_ >= config_.pauseDurationMs) {
                startRecording(nowMs, context);
            }
            break;

        case State::Syncing:
            break;

        case State::Config:
            if (context.bleConnected) {
                lastBleActivityMs_ = nowMs;
            } else if (nowMs - lastBleActivityMs_ >= config_.configTimeoutMs) {
                enter(State::Idle, nowMs);
            }
            break;
    }
}

void Controller::startRecording(uint32_t nowMs, const Context& context) {
    if (context.batteryLow) {
        feedback_ = Feedback::Refused;
        if (state_ == State::Paused) {
            enter(State::Idle, nowMs);
        }
        return;
    }
    enter(State::Recording, nowMs);
}

void Controller::stopRecording(uint32_t nowMs, const Context& context) {
    // L'enregistrement qui vient de se terminer est envoyé sans attendre.
    enter(context.provisioned ? State::Syncing : State::Idle, nowMs);
}

void Controller::onRecorderFailed(uint32_t nowMs) {
    if (state_ == State::Recording) {
        feedback_ = Feedback::RecorderError;
        enter(State::Idle, nowMs);
    }
}

void Controller::onSyncFinished(bool success, uint32_t nowMs) {
    if (state_ != State::Syncing) {
        return;
    }
    if (!success) {
        feedback_ = Feedback::SyncFailed;
    }
    enter(State::Idle, nowMs);
}

void Controller::requestSync(uint32_t nowMs) {
    if (state_ == State::Config || state_ == State::Idle) {
        enter(State::Syncing, nowMs);
    }
}

void Controller::enter(State next, uint32_t nowMs) {
    if (next == State::Syncing) {
        syncAttempted_ = true;
        lastSyncAttemptMs_ = nowMs;
    }
    if (next == State::Config) {
        configOffered_ = true;
        lastBleActivityMs_ = nowMs;
    }
    state_ = next;
    stateSinceMs_ = nowMs;
}

Feedback Controller::takeFeedback() {
    Feedback feedback = feedback_;
    feedback_ = Feedback::None;
    return feedback;
}

}  // namespace skald
